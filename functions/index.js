const admin = require("firebase-admin");
const {onDocumentCreated} = require("firebase-functions/v2/firestore");
const {onCall, HttpsError} = require("firebase-functions/v2/https");
const {logger} = require("firebase-functions");

admin.initializeApp();

const db = admin.firestore();
const FieldValue = admin.firestore.FieldValue;
const activeLivreurStatusValues = [
  "prise_en_charge",
  "en_cours",
];
const maxSimultaneousCommands = 10;
const roleCollections = [
  "admins",
  "partenaires",
  "closeuses",
  "livreurs",
  "gestionnaires_stock",
  "secretaires",
];

function cleanToken(token) {
  return typeof token === "string" ? token.trim() : "";
}

function readTokens(data) {
  const tokens = Array.isArray(data.fcmTokens) ?
    data.fcmTokens.filter((token) => typeof token === "string" && token.trim()) :
    [];
  if (!tokens.length && data.fcmToken) {
    tokens.push(data.fcmToken);
  }
  return [...new Set(tokens.map((token) => token.trim()).filter(Boolean))];
}

async function findUserAndToken(userId) {
  for (const collection of roleCollections) {
    const snap = await db.collection(collection).doc(userId).get();
    if (!snap.exists) continue;
    return {collection, tokens: readTokens(snap.data() || {})};
  }
  return {collection: null, tokens: []};
}

async function findUserCollection(userId) {
  for (const collection of roleCollections) {
    const ref = db.collection(collection).doc(userId);
    const snap = await ref.get();
    if (snap.exists) return {collection, ref, data: snap.data() || {}};
  }
  return {collection: null, ref: null, data: null};
}

function normalizeData(raw) {
  const output = {};
  if (!raw || typeof raw !== "object") return output;
  for (const [key, value] of Object.entries(raw)) {
    if (value === null || value === undefined) continue;
    output[key] = typeof value === "string" ? value : JSON.stringify(value);
  }
  return output;
}

async function cleanupTokenEverywhere(token, exceptUserId, exceptCollection) {
  for (const collection of roleCollections) {
    const byArray = await db
      .collection(collection)
      .where("fcmTokens", "array-contains", token)
      .get();
    for (const doc of byArray.docs) {
      if (doc.id === exceptUserId && collection === exceptCollection) continue;
      const remaining = readTokens(doc.data()).filter((value) => value !== token);
      await doc.ref.update({
        fcmTokens: FieldValue.arrayRemove(token),
        fcmToken: remaining[0] || null,
      });
    }

    const byLegacy = await db
      .collection(collection)
      .where("fcmToken", "==", token)
      .get();
    for (const doc of byLegacy.docs) {
      if (doc.id === exceptUserId && collection === exceptCollection) continue;
      const remaining = readTokens(doc.data()).filter((value) => value !== token);
      await doc.ref.update({
        fcmTokens: remaining,
        fcmToken: remaining[0] || null,
      });
    }
  }
}

function assertAuthenticated(request) {
  if (!request.auth || !request.auth.uid) {
    throw new HttpsError("unauthenticated", "Vous devez être connecté.");
  }
  return request.auth.uid;
}

function notificationData(userId, title, body, type, data) {
  return {
    userId,
    title,
    body,
    type,
    isRead: false,
    data: {...data, targetUserId: userId},
    createdAt: FieldValue.serverTimestamp(),
  };
}

exports.registerFcmToken = onCall({cors: true}, async (request) => {
  const userId = assertAuthenticated(request);
  const token = cleanToken(request.data && request.data.token);
  if (!token) {
    throw new HttpsError("invalid-argument", "Token FCM manquant.");
  }

  const {collection, ref} = await findUserCollection(userId);
  if (!collection || !ref) {
    throw new HttpsError("not-found", "Utilisateur introuvable.");
  }

  await cleanupTokenEverywhere(token, userId, collection);
  await ref.update({
    fcmTokens: FieldValue.arrayUnion(token),
    fcmToken: token,
  });

  return {success: true};
});

exports.unregisterFcmToken = onCall({cors: true}, async (request) => {
  const userId = assertAuthenticated(request);
  const token = cleanToken(request.data && request.data.token);
  if (!token) return {success: true};

  const {ref} = await findUserCollection(userId);
  if (!ref) return {success: true};

  await ref.update({fcmTokens: FieldValue.arrayRemove(token)});
  const updated = await ref.get();
  const remaining = readTokens(updated.data() || {}).filter((value) => value !== token);
  await ref.update({fcmToken: remaining[0] || null});

  return {success: true};
});

exports.cleanupFcmToken = onCall({cors: true}, async (request) => {
  const userId = assertAuthenticated(request);
  const token = cleanToken(request.data && request.data.token);
  if (!token) return {success: true};

  const {collection} = await findUserCollection(userId);
  await cleanupTokenEverywhere(token, userId, collection);
  return {success: true};
});

// Calcule la quantité totale de commandes en cours pour un livreur et un produit
async function getQuantiteCommandesEnCours(livreurId, produitId, transaction) {
  const commandesRef = db
    .collection("commandes")
    .where("livreurId", "==", livreurId)
    .where("status", "in", ["prise_en_charge", "en_cours", "en_attente_paiement"]);
  const commandesSnap = await transaction.get(commandesRef);
  
  let total = 0;
  for (const doc of commandesSnap.docs) {
    const data = doc.data() || {};
    
    // Vérifier les lignes de commande (nouveau format)
    if (Array.isArray(data.lignes)) {
      for (const ligne of data.lignes) {
        if (typeof ligne === "object" && ligne.produitId === produitId) {
          total += Number(ligne.quantite || 0);
        }
      }
    }
    // Vérifier le format legacy
    else if (data.produitId === produitId) {
      total += Number(data.quantity || 0);
    }
  }
  
  return total;
}

exports.takeCommande = onCall({cors: true}, async (request) => {
  const livreurId = assertAuthenticated(request);
  const payload = request.data || {};
  const commandeId = typeof payload.commandeId === "string" ?
    payload.commandeId.trim() : "";
  const requestedLivreurId = typeof payload.livreurId === "string" ?
    payload.livreurId.trim() : "";

  if (!commandeId) {
    throw new HttpsError("invalid-argument", "Commande manquante.");
  }
  if (requestedLivreurId && requestedLivreurId !== livreurId) {
    throw new HttpsError("permission-denied", "Livreur non autorisé.");
  }

  const livreurRef = db.collection("livreurs").doc(livreurId);
  const livreurSnap = await livreurRef.get();
  if (!livreurSnap.exists) {
    throw new HttpsError("permission-denied", "Compte livreur introuvable.");
  }
  const livreur = livreurSnap.data() || {};
  if (livreur.isActive === false || livreur.isAvailable !== true) {
    throw new HttpsError("failed-precondition", "Activez votre disponibilité d'abord.");
  }

  await db.runTransaction(async (transaction) => {
    const activeQuery = db
      .collection("commandes")
      .where("livreurId", "==", livreurId)
      .where("status", "in", activeLivreurStatusValues);
    const activeSnapshot = await transaction.get(activeQuery);
    if (activeSnapshot.size >= maxSimultaneousCommands) {
      throw new HttpsError(
        "failed-precondition",
        "Vous avez atteint la limite de commandes actives. Terminez-en une pour en prendre une nouvelle.",
      );
    }

    const commandeRef = db.collection("commandes").doc(commandeId);
    const commandeSnap = await transaction.get(commandeRef);
    if (!commandeSnap.exists) {
      throw new HttpsError("not-found", "Commande introuvable.");
    }
    const commande = commandeSnap.data() || {};
    if (commande.status !== "en_attente") {
      throw new HttpsError("failed-precondition", "Commande déjà prise ou indisponible.");
    }

    const partenaireIds = new Set(
      Array.isArray(livreur.partenaireIds) ?
        livreur.partenaireIds.filter((id) => typeof id === "string" && id.trim()) :
        [],
    );
    if (typeof livreur.partenaireId === "string" && livreur.partenaireId.trim()) {
      partenaireIds.add(livreur.partenaireId.trim());
    }
    if (!partenaireIds.has(commande.partenaireId)) {
      throw new HttpsError("permission-denied", "Commande hors partenaire autorisé.");
    }

    // Vérifier le stock pour chaque produit de la commande
    // Traiter à la fois le format legacy et le format lignes
    const lignes = Array.isArray(commande.lignes) && commande.lignes.length > 0 
      ? commande.lignes 
      : [{
          produitId: commande.produitId,
          produitNom: commande.produitNom,
          quantite: commande.quantity,
        }];

    // Vérifier chaque produit
    for (const ligne of lignes) {
      const produitId = typeof ligne.produitId === "string" ? ligne.produitId : "";
      const quantite = Number.isInteger(ligne.quantite) ? ligne.quantite : Number(ligne.quantite || 0);
      
      if (!produitId || quantite <= 0) {
        throw new HttpsError("failed-precondition", "Produit ou quantité invalide.");
      }

      const stockRef = db.collection("stock_livreurs").doc(`${livreurId}_${produitId}`);
      const stockSnap = await transaction.get(stockRef);
      if (!stockSnap.exists) {
        throw new HttpsError("failed-precondition", `Stock livreur introuvable pour ${ligne.produitNom || "ce produit"}.`);
      }
      
      const stock = stockSnap.data() || {};
      const stockPhysique = Number(stock.quantite || 0);
      const quantiteEnCours = await getQuantiteCommandesEnCours(livreurId, produitId, transaction);
      const totalNecessaire = quantiteEnCours + quantite;
      
      if (stockPhysique < totalNecessaire) {
        throw new HttpsError(
          "failed-precondition",
          `Stock insuffisant pour ${ligne.produitNom || "ce produit"}. Vous avez ${stockPhysique} en stock et ${quantiteEnCours} déjà engagé(s) pour des commandes en cours.`,
        );
      }
    }

    // Mettre à jour la commande (sans réserver le stock)
    transaction.update(commandeRef, {
      status: "prise_en_charge",
      livreurId,
      takenAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    
    transaction.set(db.collection("activity_log").doc(), {
      userId: livreurId,
      action: "statut_modifie",
      targetType: "commande",
      targetId: commandeId,
      details: {
        oldStatus: commande.status,
        newStatus: "prise_en_charge",
      },
      timestamp: FieldValue.serverTimestamp(),
    });

    const recipients = [...new Set([commande.partenaireId, commande.closeuseId].filter(Boolean))];
    for (const userId of recipients) {
      transaction.set(
        db.collection("notifications").doc(),
        notificationData(
          userId,
          "Commande prise en charge",
          `${commande.produitNom || "Produit"} × ${commande.quantity} — Prise en charge par un livreur`,
          "commande_prise_en_charge",
          {commandeId, status: "prise_en_charge", livreurId},
        ),
      );
    }
  });

  return {success: true};
});

exports.pushNotificationOnCreate = onDocumentCreated(
  "notifications/{notificationId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const notification = snap.data() || {};
    const userId = notification.userId;
    if (!userId) {
      logger.warn("Notification sans userId", {notificationId: snap.id});
      return;
    }

    const {collection, tokens} = await findUserAndToken(userId);
    if (!tokens.length) {
      logger.info("Aucun token FCM trouve", {userId, collection});
      return;
    }

    const title = notification.title || "Notification";
    const body = notification.body || "";
    const data = normalizeData(notification.data);

    const invalidTokens = [];

    for (const token of tokens) {
      const message = {
        token,
        notification: {title, body},
        data: {
          ...data,
          targetUserId: userId,
          notificationId: snap.id,
          type: notification.type || "",
        },
        android: {
          priority: "high",
        },
        apns: {
          payload: {
            aps: {
              sound: "default",
            },
          },
        },
      };

      try {
        await admin.messaging().send(message);
        logger.info("Push envoyee", {
          userId,
          notificationId: snap.id,
          collection,
        });
      } catch (error) {
        logger.error("Echec envoi push", {
          userId,
          notificationId: snap.id,
          code: error.code,
          message: error.message,
          token,
        });
        if (
          error.code === "messaging/registration-token-not-registered" ||
          error.code === "messaging/invalid-registration-token"
        ) {
          invalidTokens.push(token);
        }
      }
    }

    if (collection && invalidTokens.length) {
      const remainingTokens = tokens.filter((token) => !invalidTokens.includes(token));
      await db.collection(collection).doc(userId).update({
        fcmTokens: remainingTokens,
        fcmToken: remainingTokens[0] || null,
      });
    }
  },
);

// ── Hard delete a soft-deleted product ────────────────────────────────────────
// Called after 30s grace period. Only deletes if no active commandes remain.
exports.hardDeleteProduit = onCall({cors: true}, async (request) => {
  const adminId = assertAuthenticated(request);
  const payload = request.data || {};
  const produitId = typeof payload.produitId === "string" ? payload.produitId.trim() : "";
  if (!produitId) {
    throw new HttpsError("invalid-argument", "produitId manquant.");
  }

  // Check for active commandes with this product
  const activeStatuses = ["en_attente", "prise_en_charge", "en_cours", "tentative_echouee"];
  const activeSnapshot = await db.collection("commandes")
    .where("produitId", "==", produitId)
    .where("status", "in", activeStatuses)
    .get();

  if (activeSnapshot.size > 0) {
    throw new HttpsError(
      "failed-precondition",
      `Impossible de supprimer: ${activeSnapshot.size} commande(s) en cours avec ce produit.`,
    );
  }

  const batch = db.batch();

  // Delete the product document
  batch.delete(db.collection("produits_catalogue").doc(produitId));

  // Delete all stock_livreurs entries for this product
  const stockSnapshot = await db.collection("stock_livreurs")
    .where("produitId", "==", produitId)
    .get();
  for (const doc of stockSnapshot.docs) {
    batch.delete(doc.ref);
  }

  // Activity log
  batch.set(db.collection("activity_log").doc(), {
    userId: adminId,
    action: "produit_supprime_definitivement",
    targetType: "produit_catalogue",
    targetId: produitId,
    details: {hardDelete: true},
    timestamp: FieldValue.serverTimestamp(),
  });

  await batch.commit();
  return {success: true};
});

// ── Scheduled cleanup for soft-deleted products ──────────────────────────────
// Triggered when a product_cleanup_task document is created (after 30s delay).
// Checks if active commandes still exist; if not, hard-deletes the product.
exports.cleanupDeletedProduct = onDocumentCreated(
  "product_cleanup_tasks/{taskId}",
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const task = snap.data() || {};
    const produitId = task.produitId;
    const taskRef = snap.ref;

    if (!produitId || task.status !== "pending") return;

    // Mark task as processing
    await taskRef.update({status: "processing"});

    // Wait until scheduled time (at least 35 seconds after creation)
    const scheduledAt = task.scheduledAt;
    if (scheduledAt) {
      const waitMs = scheduledAt.toDate().getTime() - Date.now();
      if (waitMs > 0) {
        await new Promise((resolve) => setTimeout(resolve, Math.min(waitMs, 60000)));
      }
    }

    // Check for active commandes
    const activeStatuses = ["en_attente", "prise_en_charge", "en_cours", "tentative_echouee"];
    const activeSnapshot = await db.collection("commandes")
      .where("produitId", "==", produitId)
      .where("status", "in", activeStatuses)
      .get();

    if (activeSnapshot.size > 0) {
      // Still has active commandes — mark task as deferred
      await taskRef.update({
        status: "deferred",
        reason: `${activeSnapshot.size} commande(s) encore en cours`,
        checkedAt: FieldValue.serverTimestamp(),
      });
      logger.info("Product cleanup deferred", {produitId, activeCount: activeSnapshot.size});
      return;
    }

    // No active commandes — hard delete
    const batch = db.batch();
    batch.delete(db.collection("produits_catalogue").doc(produitId));

    const stockSnapshot = await db.collection("stock_livreurs")
      .where("produitId", "==", produitId)
      .get();
    for (const doc of stockSnapshot.docs) {
      batch.delete(doc.ref);
    }

    batch.set(db.collection("activity_log").doc(), {
      userId: task.adminId || "system",
      action: "produit_supprime_definitivement",
      targetType: "produit_catalogue",
      targetId: produitId,
      details: {hardDelete: true, produitNom: task.produitNom || ""},
      timestamp: FieldValue.serverTimestamp(),
    });

    await batch.commit();

    // Mark task as completed
    await taskRef.update({
      status: "completed",
      completedAt: FieldValue.serverTimestamp(),
    });

    logger.info("Product hard-deleted by cleanup", {produitId});
  },
);
