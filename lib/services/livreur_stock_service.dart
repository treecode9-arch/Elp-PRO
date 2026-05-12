import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../config/app_constants.dart';
import '../models/commande.dart';
import '../models/demande_reappro.dart';
import '../models/stock_livreur.dart';
import '../utils/firestore_parsers.dart';
import 'notification_service.dart';
import 'user_service.dart';

class LivreurStockService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();
  final UserService _userService = UserService();

  CollectionReference get _stockLivreursRef =>
      _firestore.collection(AppConstants.stockLivreursCollection);
  CollectionReference get _demandesRef =>
      _firestore.collection(AppConstants.demandesReapproCollection);
  CollectionReference get _produitsRef =>
      _firestore.collection(AppConstants.produitsCollection);
  CollectionReference get _mouvementsRef =>
      _firestore.collection(AppConstants.mouvementsStockCollection);

  String stockDocId({required String livreurId, required String produitId}) {
    return '${livreurId}_$produitId';
  }

  Stream<List<StockLivreur>> watchStockLivreurByPartenaire({
    required String livreurId,
    required String partenaireId,
  }) {
    if (livreurId.isEmpty || partenaireId.isEmpty) {
      return Stream.value([]);
    }
    return _stockLivreursRef
        .where('livreurId', isEqualTo: livreurId)
        .where('partenaireId', isEqualTo: partenaireId)
        .orderBy('produitNom')
        .snapshots()
        .map((s) => s.docs
            .map((d) => StockLivreur.fromFirestore(d))
            .where((s) => !s.isProduitDeleted)
            .toList());
  }

  Stream<List<DemandeReappro>> watchDemandesByPartenaire(String partenaireId) {
    if (partenaireId.isEmpty) return Stream.value([]);
    return _demandesRef
        .where('partenaireId', isEqualTo: partenaireId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (s) => s.docs.map((d) => DemandeReappro.fromFirestore(d)).toList(),
        );
  }

  Stream<List<StockLivreur>> watchAllStocksByPartenaire(String partenaireId) {
    if (partenaireId.isEmpty) return Stream.value([]);
    return _stockLivreursRef
        .where('partenaireId', isEqualTo: partenaireId)
        .orderBy('livreurId')
        .orderBy('produitNom')
        .snapshots()
        .map((s) => s.docs
            .map((d) => StockLivreur.fromFirestore(d))
            .where((s) => !s.isProduitDeleted)
            .toList());
  }

  Future<void> creerDemandeReappro({
    required String partenaireId,
    required String livreurId,
    required String livreurNom,
    required String produitId,
    required String produitNom,
    required int quantiteDemandee,
    String? noteLivreur,
  }) async {
    final ref = await _demandesRef.add({
      'partenaireId': partenaireId,
      'livreurId': livreurId,
      'livreurNom': livreurNom,
      'produitId': produitId,
      'produitNom': produitNom,
      'quantiteDemandee': quantiteDemandee,
      'quantiteServie': 0,
      'status': DemandeReapproStatus.enAttente.firestoreValue,
      'noteLivreur': noteLivreur,
      'createdAt': Timestamp.fromDate(DateTime.now()),
    });

    final gestionnaireIds = await _userService
        .getGestionnaireStockIdsByPartenaire(partenaireId);
    if (gestionnaireIds.isNotEmpty) {
      await _notificationService.sendToMultiple(
        userIds: gestionnaireIds,
        title: 'Nouvelle demande de réappro',
        body: '$livreurNom demande $quantiteDemandee × $produitNom',
        type: 'stock_demande_reappro',
        data: {
          'demandeId': ref.id,
          'livreurId': livreurId,
          'partenaireId': partenaireId,
          'produitId': produitId,
        },
      );
    }
  }

  Future<void> attribuerStockInitial({
    required String partenaireId,
    required String livreurId,
    required String livreurNom,
    required String produitId,
    required String produitNom,
    required int quantite,
    required String gestionnaireId,
    String? note,
  }) async {
    if (quantite <= 0) {
      throw ArgumentError('La quantité doit être supérieure à zéro');
    }

    final produitRef = _produitsRef.doc(produitId);
    final stockRef = _stockLivreursRef.doc(
      stockDocId(livreurId: livreurId, produitId: produitId),
    );
    final allocRef = _firestore
        .collection(AppConstants.stockGestionnairesCollection)
        .doc('${gestionnaireId}_$produitId');
    // Pre-check: are there any allocations for this produit?
    final allocsSnap = await _firestore
        .collection(AppConstants.stockGestionnairesCollection)
        .where('produitId', isEqualTo: produitId)
        .get();
    final hasAnyAllocation = allocsSnap.docs.isNotEmpty;
    if (hasAnyAllocation) {
      final allocDoc = await allocRef.get();
      if (!allocDoc.exists) {
        throw StateError('Vous n\'avez pas d\'allocation pour ce produit. Contactez l\'admin.');
      }
    }
    final now = DateTime.now();

    await _firestore.runTransaction((transaction) async {
      final produitDoc = await transaction.get(produitRef);
      final stockDoc = await transaction.get(stockRef);
      // Read allocation BEFORE any writes
      DocumentSnapshot<Map<String, dynamic>>? allocDoc;
      if (hasAnyAllocation) {
        allocDoc = await transaction.get(allocRef);
        if (allocDoc.exists) {
          final allocData = allocDoc.data() as Map<String, dynamic>;
          final allocAllouee = parseFirestoreInt(allocData['quantiteAllouee']);
          final allocSortie = parseFirestoreInt(allocData['quantiteSortie']);
          final allocDisponible = allocAllouee - allocSortie;
          if (quantite > allocDisponible) {
            throw StateError('Stock alloué insuffisant ($allocDisponible dispo)');
          }
        }
      }

      if (!produitDoc.exists) {
        throw StateError('Produit introuvable');
      }

      if (hasAnyAllocation && allocDoc != null && allocDoc.exists) {
        // Nouveau modèle: le stock physique est chez le gestionnaire. On
        // incrémente seulement `quantiteSortie` sur son allocation. L'entrepôt
        // `stockDisponible` n'est pas modifié (il l'a été à l'allocation).
        final allocData = allocDoc.data() as Map<String, dynamic>;
        final allocSortie = parseFirestoreInt(allocData['quantiteSortie']);
        transaction.update(allocRef, {
          'quantiteSortie': allocSortie + quantite,
          'updatedAt': Timestamp.fromDate(now),
        });
      } else {
        // Fallback legacy: aucune allocation n'existe pour ce produit → on
        // débite directement l'entrepôt comme avant.
        final produitData = produitDoc.data() as Map<String, dynamic>;
        final stockEntrepot = parseFirestoreInt(produitData['stockDisponible']);
        if (quantite > stockEntrepot) {
          throw StateError('Stock entrepôt insuffisant');
        }
        transaction.update(produitRef, {
          'stockDisponible': stockEntrepot - quantite,
        });
      }

      final stockDataMap = stockDoc.exists
          ? stockDoc.data() as Map<String, dynamic>
          : null;
      final currentStock = parseFirestoreInt(stockDataMap?['quantite']);
      final seuilAlerte = parseFirestoreInt(
        stockDataMap?['seuilAlerte'],
        fallback: 5,
      );

      final stockData = {
        'livreurId': livreurId,
        'partenaireId': partenaireId,
        'produitId': produitId,
        'produitNom': produitNom,
        'quantite': currentStock + quantite,
        'quantiteReservee': 0,
        'seuilAlerte': seuilAlerte,
        'gestionnaireId': gestionnaireId,
        'updatedAt': Timestamp.fromDate(now),
      };
      if (stockDoc.exists) {
        transaction.update(stockRef, stockData);
      } else {
        transaction.set(stockRef, stockData);
      }

      transaction.set(_mouvementsRef.doc(), {
        'partenaireId': partenaireId,
        'produitId': produitId,
        'produitNom': produitNom,
        'type': 'sortie',
        'quantite': quantite,
        'note': note ?? 'Attribution initiale livreur $livreurNom',
        'userId': gestionnaireId,
        'createdAt': Timestamp.fromDate(now),
      });
    });
  }

  Future<void> traiterDemande({
    required DemandeReappro demande,
    required int quantiteServie,
    required String gestionnaireId,
    String? noteGestionnaire,
  }) async {
    if (quantiteServie < 0) {
      throw ArgumentError('La quantité servie ne peut pas être négative');
    }

    final demandeRef = _demandesRef.doc(demande.id);
    final produitRef = _produitsRef.doc(demande.produitId);
    final stockRef = _stockLivreursRef.doc(
      stockDocId(livreurId: demande.livreurId, produitId: demande.produitId),
    );
    debugPrint('═══ traiterDemande START ═══');
    debugPrint('gestionnaireId=$gestionnaireId, produitId=${demande.produitId}, quantiteServie=$quantiteServie');
    debugPrint('allocDocId=${gestionnaireId}_${demande.produitId}');

    final allocRef = _firestore
        .collection(AppConstants.stockGestionnairesCollection)
        .doc('${gestionnaireId}_${demande.produitId}');
    // Pre-check: are there any allocations for this produit? (outside transaction — queries not supported)
    final allocsSnap = await _firestore
        .collection(AppConstants.stockGestionnairesCollection)
        .where('produitId', isEqualTo: demande.produitId)
        .get();
    final hasAnyAllocation = allocsSnap.docs.isNotEmpty;
    debugPrint('hasAnyAllocation=$hasAnyAllocation (found ${allocsSnap.docs.length} alloc docs for produitId=${demande.produitId})');
    if (hasAnyAllocation) {
      final allocDoc = await allocRef.get();
      debugPrint('allocDoc.exists=${allocDoc.exists}');
      if (!allocDoc.exists) {
        debugPrint('ERROR: gestionnaire has no allocation for this produit!');
        throw StateError('Vous n\'avez pas d\'allocation pour ce produit. Contactez l\'admin.');
      }
      final allocData = allocDoc.data() as Map<String, dynamic>;
      debugPrint('allocData=$allocData');
    }
    final now = DateTime.now();

    await _firestore.runTransaction((transaction) async {
      final demandeDoc = await transaction.get(demandeRef);
      if (!demandeDoc.exists) {
        throw StateError('Demande introuvable');
      }
      final currentDemande = DemandeReappro.fromFirestore(demandeDoc);
      if (currentDemande.status != DemandeReapproStatus.enAttente) {
        throw StateError('Demande déjà traitée');
      }

      final produitDoc = await transaction.get(produitRef);
      if (!produitDoc.exists) {
        throw StateError('Produit introuvable');
      }
      final stockDoc = quantiteServie > 0
          ? await transaction.get(stockRef)
          : null;

      // Read gestionnaire allocation BEFORE any writes (Firestore requirement)
      DocumentSnapshot<Map<String, dynamic>>? allocDoc;
      if (quantiteServie > 0 && hasAnyAllocation) {
        debugPrint('Inside transaction: reading allocRef (before writes)...');
        allocDoc = await transaction.get(allocRef);
        debugPrint('Inside transaction: allocDoc.exists=${allocDoc.exists}');
        if (allocDoc.exists) {
          final allocData = allocDoc.data() as Map<String, dynamic>;
          final allocAllouee = parseFirestoreInt(allocData['quantiteAllouee']);
          final allocSortie = parseFirestoreInt(allocData['quantiteSortie']);
          final allocDisponible = allocAllouee - allocSortie;
          debugPrint('allocAllouee=$allocAllouee, allocSortie=$allocSortie, allocDisponible=$allocDisponible');
          if (quantiteServie > allocDisponible) {
            debugPrint('ERROR: quantiteServie=$quantiteServie > allocDisponible=$allocDisponible');
            throw StateError('Stock alloué insuffisant ($allocDisponible dispo)');
          }
        } else {
          debugPrint('WARNING: allocDoc does not exist inside transaction');
        }
      }

      final bool refusee = quantiteServie == 0;
      final bool partielle =
          quantiteServie > 0 &&
          quantiteServie < currentDemande.quantiteDemandee;
      final status = refusee
          ? DemandeReapproStatus.refusee
          : partielle
          ? DemandeReapproStatus.partielle
          : DemandeReapproStatus.validee;

      transaction.update(demandeRef, {
        'status': status.firestoreValue,
        'quantiteServie': quantiteServie,
        'noteGestionnaire': noteGestionnaire,
        'processedAt': Timestamp.fromDate(now),
        'processedBy': gestionnaireId,
      });

      if (quantiteServie > 0) {
        if (hasAnyAllocation && allocDoc != null && allocDoc.exists) {
          // Nouveau modèle: on marque seulement que le gestionnaire a sorti la
          // quantité de son stock alloué. L'entrepôt a déjà été débité à
          // l'allocation initiale.
          final allocData = allocDoc.data() as Map<String, dynamic>;
          final allocSortie = parseFirestoreInt(allocData['quantiteSortie']);
          final newSortie = allocSortie + quantiteServie;
          debugPrint('UPDATING allocRef: quantiteSortie $allocSortie → $newSortie');
          transaction.update(allocRef, {
            'quantiteSortie': newSortie,
            'updatedAt': Timestamp.fromDate(now),
          });
          debugPrint('allocRef update QUEUED in transaction');
        } else {
          // Fallback legacy: pas d'allocation → débit direct de l'entrepôt.
          final produitData = produitDoc.data() as Map<String, dynamic>;
          final stockEntrepot = parseFirestoreInt(produitData['stockDisponible']);
          if (quantiteServie > stockEntrepot) {
            throw StateError('Stock entrepôt insuffisant');
          }
          transaction.update(produitRef, {
            'stockDisponible': stockEntrepot - quantiteServie,
          });
        }

        final stockDataMap = stockDoc!.exists
            ? stockDoc.data() as Map<String, dynamic>
            : null;
        final currentStock = parseFirestoreInt(stockDataMap?['quantite']);
        final seuilAlerte = parseFirestoreInt(
          stockDataMap?['seuilAlerte'],
          fallback: 5,
        );

        final stockData = {
          'livreurId': currentDemande.livreurId,
          'partenaireId': currentDemande.partenaireId,
          'produitId': currentDemande.produitId,
          'produitNom': currentDemande.produitNom,
          'quantite': currentStock + quantiteServie,
          'quantiteReservee': 0,
          'seuilAlerte': seuilAlerte,
          'gestionnaireId': gestionnaireId,
          'updatedAt': Timestamp.fromDate(now),
        };
        if (stockDoc.exists) {
          transaction.update(stockRef, stockData);
        } else {
          transaction.set(stockRef, stockData);
        }

        transaction.set(_mouvementsRef.doc(), {
          'partenaireId': currentDemande.partenaireId,
          'produitId': currentDemande.produitId,
          'produitNom': currentDemande.produitNom,
          'type': 'sortie',
          'quantite': quantiteServie,
          'note': 'Réappro livreur ${currentDemande.livreurNom}',
          'userId': gestionnaireId,
          'createdAt': Timestamp.fromDate(now),
        });
      }
    });

    final status = quantiteServie == 0
        ? DemandeReapproStatus.refusee
        : (quantiteServie < demande.quantiteDemandee
              ? DemandeReapproStatus.partielle
              : DemandeReapproStatus.validee);

    await _notificationService.sendNotification(
      userId: demande.livreurId,
      title: 'Demande de réappro traitée',
      body:
          '$demande.produitNom — ${status.label} ($quantiteServie/${demande.quantiteDemandee})',
      type: 'stock_demande_traitee',
      data: {
        'demandeId': demande.id,
        'produitId': demande.produitId,
        'status': status.firestoreValue,
        'quantiteServie': quantiteServie,
      },
    );
  }

  Future<void> retirerStockLivreur({
    required String partenaireId,
    required String livreurId,
    required String livreurNom,
    required String produitId,
    required String produitNom,
    required int quantite,
    required String gestionnaireId,
    String? note,
    @Deprecated('Plus utilisé : les réservations sont supprimées.') bool force = false,
  }) async {
    if (quantite <= 0) {
      throw ArgumentError('La quantité doit être supérieure à zéro');
    }

    final stockRef = _stockLivreursRef.doc(
      stockDocId(livreurId: livreurId, produitId: produitId),
    );
    final allocRef = _firestore
        .collection(AppConstants.stockGestionnairesCollection)
        .doc('${gestionnaireId}_$produitId');
    final produitRef = _produitsRef.doc(produitId);

    final allocsSnap = await _firestore
        .collection(AppConstants.stockGestionnairesCollection)
        .where('produitId', isEqualTo: produitId)
        .get();
    final hasAnyAllocation = allocsSnap.docs.isNotEmpty;
    final now = DateTime.now();

    await _firestore.runTransaction((transaction) async {
      // ── ALL READS FIRST (Firestore requirement) ─────────────────────────
      final stockDoc = await transaction.get(stockRef);
      if (!stockDoc.exists) {
        throw StateError('Stock livreur introuvable pour ce produit');
      }
      DocumentSnapshot<Map<String, dynamic>>? allocDoc;
      if (hasAnyAllocation) {
        allocDoc = await transaction.get(allocRef);
      }
      // Read the produit only if we'll need it (legacy fallback).
      DocumentSnapshot? produitDoc;
      final useFallback = !(hasAnyAllocation && allocDoc != null && allocDoc.exists);
      if (useFallback) {
        produitDoc = await transaction.get(produitRef);
      }

      // ── VALIDATION ──────────────────────────────────────────────────────
      final stockData = stockDoc.data() as Map<String, dynamic>;
      final currentStock = parseFirestoreInt(stockData['quantite']);

      if (quantite > currentStock) {
        throw StateError(
          'Quantité supérieure au stock total ($currentStock unités)',
        );
      }

      // 1. Retirer du stock livreur (les réservations n'existent plus)
      final newStock = currentStock - quantite;
      transaction.update(stockRef, {
        'quantite': newStock,
        'quantiteReservee': 0,
        'updatedAt': Timestamp.fromDate(now),
      });

      // 2. Recréditer l'allocation du gestionnaire qui avait ravitaillé le
      //    livreur. La quantité retirée retourne dans SON stock alloué
      //    (quantiteSortie -= quantite), et non dans le stock entrepôt global.
      if (hasAnyAllocation && allocDoc != null && allocDoc.exists) {
        final allocData = allocDoc.data() as Map<String, dynamic>;
        final allocSortie = parseFirestoreInt(allocData['quantiteSortie']);
        final newSortie = (allocSortie - quantite).clamp(0, allocSortie);
        transaction.update(allocRef, {
          'quantiteSortie': newSortie,
          'updatedAt': Timestamp.fromDate(now),
        });
      } else if (produitDoc != null && produitDoc.exists) {
        // Fallback legacy: pas d'allocation → la quantité retirée retourne
        // directement à l'entrepôt.
        final produitData = produitDoc.data() as Map<String, dynamic>;
        final stockEntrepot = parseFirestoreInt(produitData['stockDisponible']);
        transaction.update(produitRef, {
          'stockDisponible': stockEntrepot + quantite,
        });
      }

      // 4. Enregistrer le mouvement
      transaction.set(_mouvementsRef.doc(), {
        'partenaireId': partenaireId,
        'produitId': produitId,
        'produitNom': produitNom,
        'type': 'entree',
        'quantite': quantite,
        'note': note ?? 'Retrait stock livreur $livreurNom par gestionnaire',
        'userId': gestionnaireId,
        'createdAt': Timestamp.fromDate(now),
      });
    });

    await _notificationService.sendNotification(
      userId: livreurId,
      title: 'Stock retiré',
      body: '$quantite × $produitNom retiré(s) de votre stock par le gestionnaire.',
      type: 'stock_retire',
      data: {
        'produitId': produitId,
        'quantite': quantite,
      },
    );
  }

  Future<void> decrementStockLivreur({
    required String livreurId,
    required String produitId,
    required int quantite,
    required String userId,
    String? note,
  }) async {
    if (quantite <= 0) return;
    final stockRef = _stockLivreursRef.doc(
      stockDocId(livreurId: livreurId, produitId: produitId),
    );
    final now = DateTime.now();

    await _firestore.runTransaction((transaction) async {
      final stockDoc = await transaction.get(stockRef);
      if (!stockDoc.exists) return;
      final data = stockDoc.data() as Map<String, dynamic>;
      final currentStock = parseFirestoreInt(data['quantite']);
      final newStock = (currentStock - quantite).clamp(0, currentStock);
      transaction.update(stockRef, {
        'quantite': newStock,
        'updatedAt': Timestamp.fromDate(now),
      });

      transaction.set(_mouvementsRef.doc(), {
        'partenaireId': data['partenaireId'],
        'produitId': produitId,
        'produitNom': data['produitNom'] ?? '',
        'type': 'sortie',
        'quantite': quantite,
        'note': note ?? 'Décrément suite à problème/échec livraison',
        'userId': userId,
        'createdAt': Timestamp.fromDate(now),
      });
    });
  }

  /// Calcule la quantité totale nécessaire pour toutes les commandes en cours d'un livreur pour un produit
  Future<int> _getQuantiteCommandesEnCours({
    required String livreurId,
    required String produitId,
  }) async {
    final commandes = await _firestore
        .collection('commandes')
        .where('livreurId', isEqualTo: livreurId)
        .where('status', whereIn: [
          'prise_en_charge',
          'en_cours',
          'en_attente_paiement',
        ])
        .get();

    int total = 0;
    for (var doc in commandes.docs) {
      final data = doc.data() as Map<String, dynamic>;
      
      // Vérifier les lignes de commande (nouveau format)
      if (data.containsKey('lignes') && data['lignes'] is List) {
        final lignes = data['lignes'] as List;
        for (var ligne in lignes) {
          if (ligne is Map && ligne['produitId'] == produitId) {
            total += parseFirestoreInt(ligne['quantite']);
          }
        }
      }
      // Vérifier le format legacy
      else if (data.containsKey('legacyProduitId') && data['legacyProduitId'] == produitId) {
        total += parseFirestoreInt(data['quantity']);
      }
    }
    return total;
  }

  Future<bool> canTakeCommande({
    required String livreurId,
    required String produitId,
    required int quantite,
  }) async {
    final stockDoc = await _stockLivreursRef
        .doc(stockDocId(livreurId: livreurId, produitId: produitId))
        .get();
    if (!stockDoc.exists) return false;
    final data = stockDoc.data() as Map<String, dynamic>;
    if (data['isProduitDeleted'] == true) return false;
    
    final stockPhysique = parseFirestoreInt(data['quantite']);
    final quantiteEnCours = await _getQuantiteCommandesEnCours(
      livreurId: livreurId,
      produitId: produitId,
    );
    final totalNecessaire = quantiteEnCours + quantite;
    
    return stockPhysique >= totalNecessaire;
  }

  /// Check stock availability for a multi-product commande.
  /// Returns null if all products are available, or the first unavailable product name.
  Future<String?> canTakeMultiProductCommande({
    required String livreurId,
    required List<LigneCommande> lignes,
  }) async {
    // Récupérer d'abord toutes les quantités en cours pour tous les produits concernés
    final Map<String, int> quantitesEnCours = {};
    for (final ligne in lignes) {
      final qty = await _getQuantiteCommandesEnCours(
        livreurId: livreurId,
        produitId: ligne.produitId,
      );
      quantitesEnCours[ligne.produitId] = qty;
    }

    for (final ligne in lignes) {
      final stockDoc = await _stockLivreursRef
          .doc(stockDocId(livreurId: livreurId, produitId: ligne.produitId))
          .get();
      if (!stockDoc.exists) return ligne.produitNom;
      final data = stockDoc.data() as Map<String, dynamic>;
      if (data['isProduitDeleted'] == true) return ligne.produitNom;
      
      final stockPhysique = parseFirestoreInt(data['quantite']);
      final quantiteEnCours = quantitesEnCours[ligne.produitId] ?? 0;
      final totalNecessaire = quantiteEnCours + ligne.quantite;
      
      if (stockPhysique < totalNecessaire) return ligne.produitNom;
    }
    return null;
  }
}
