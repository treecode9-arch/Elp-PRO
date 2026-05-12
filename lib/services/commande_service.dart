import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/app_constants.dart';
import '../models/commande.dart';
import '../models/enums.dart';
import '../models/activity_log.dart';
import '../utils/firestore_parsers.dart';
import 'notification_service.dart';
import 'anti_fraude_service.dart';

import 'user_service.dart';

class CommandeService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instance;
  final NotificationService _notificationService = NotificationService();
  final UserService _userService = UserService();
  final AntiFraudeService _antiFraudeService = AntiFraudeService();

  static const List<String> activeLivreurStatusValues = [
    'prise_en_charge',
    'en_cours',
  ];

  CollectionReference<Map<String, dynamic>> get _commandesRef =>
      _firestore.collection(AppConstants.commandesCollection);

  CollectionReference<Map<String, dynamic>> get _mouvementsRef =>
      _firestore.collection(AppConstants.mouvementsStockCollection);

  CollectionReference<Map<String, dynamic>> get _produitsRef =>
      _firestore.collection(AppConstants.produitsCollection);

  CollectionReference<Map<String, dynamic>> get _logRef =>
      _firestore.collection(AppConstants.activityLogCollection);

  List<String> _cleanRecipientIds(Iterable<String?> ids) {
    return ids
        .whereType<String>()
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
  }

  Future<void> _notifyUsers({
    required Iterable<String?> userIds,
    required String title,
    required String body,
    required String type,
    required Map<String, dynamic> data,
  }) async {
    final ids = _cleanRecipientIds(userIds);
    if (ids.isEmpty) return;
    await _notificationService.sendToMultiple(
      userIds: ids,
      title: title,
      body: body,
      type: type,
      data: data,
    );
  }

  static const Map<CommandeStatus, Set<CommandeStatus>>
  _allowedStatusTransitions = {
    CommandeStatus.enAttente: {
      CommandeStatus.priseEnCharge,
      CommandeStatus.annulee,
    },
    CommandeStatus.priseEnCharge: {
      CommandeStatus.enCours,
      CommandeStatus.enAttentePaiement,
      CommandeStatus.enAttente,
      CommandeStatus.tentativeEchouee,
      CommandeStatus.refusee,
      CommandeStatus.retournee,
      CommandeStatus.annulee,
    },
    CommandeStatus.enCours: {
      CommandeStatus.enAttentePaiement,
    },
    CommandeStatus.enAttentePaiement: {
      CommandeStatus.livree,
      CommandeStatus.tentativeEchouee,
      CommandeStatus.refusee,
      CommandeStatus.retournee,
    },
    CommandeStatus.tentativeEchouee: {
      CommandeStatus.priseEnCharge,
      CommandeStatus.enCours,
      CommandeStatus.refusee,
      CommandeStatus.retournee,
      CommandeStatus.annulee,
    },
    CommandeStatus.livree: {},
    CommandeStatus.refusee: {},
    CommandeStatus.retournee: {},
    CommandeStatus.annulee: {},
  };

  DocumentReference<Map<String, dynamic>> _stockLivreurRef(String livreurId, String produitId) {
    return _firestore
        .collection(AppConstants.stockLivreursCollection)
        .doc('${livreurId}_$produitId');
  }

  int _intField(Map<String, dynamic> data, String field) {
    return parseFirestoreInt(data[field]);
  }


  void _ensureTransitionAllowed(
    CommandeStatus currentStatus,
    CommandeStatus newStatus,
  ) {
    if (currentStatus == newStatus) return;
    if (!_allowedStatusTransitions[currentStatus]!.contains(newStatus)) {
      throw StateError(
        'Transition interdite: ${currentStatus.label} → ${newStatus.label}',
      );
    }
  }

  // Create commande (closeuse ou secretaire)
  Future<String> createCommande(Commande commande, String userId) async {
    debugPrint(
      '[CommandeService] createCommande: partenaireId=${commande.partenaireId}, closeuseId=${commande.closeuseId}, status=${commande.status.firestoreValue}, produit=${commande.produitNom}',
    );
    final docRef = await _commandesRef.add(commande.toFirestore());
    debugPrint('[CommandeService] commande created: id=${docRef.id}');

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: userId,
        action: 'commande_creee',
        targetType: 'commande',
        targetId: docRef.id,
        details: {
          'produit': commande.produitNom,
          'clientName': commande.client.name,
          'zone': commande.zoneId,
        },
        timestamp: DateTime.now(),
      ).toFirestore(),
    );

    // ── Notify partenaire ──
    await _notificationService.sendNotification(
      userId: commande.partenaireId,
      title: 'Nouvelle commande',
      body:
          '${commande.produitNom} × ${commande.quantity} — ${commande.client.name}',
      type: 'commande_creee',
      data: {'commandeId': docRef.id, 'status': commande.status.firestoreValue},
    );

    // ── Notify available livreurs in the zone ──
    final livreurIds = await _userService.getAvailableLivreurIdsByZone(
      commande.zoneId,
      partenaireId: commande.partenaireId,
    );
    if (livreurIds.isNotEmpty) {
      await _notificationService.sendToMultiple(
        userIds: livreurIds,
        title: 'Nouvelle commande disponible',
        body:
            '${commande.produitNom} × ${commande.quantity} — Zone ${commande.zoneId}',
        type: 'commande_disponible',
        data: {'commandeId': docRef.id, 'zoneId': commande.zoneId},
      );
    }

    return docRef.id;
  }

  // Get a single commande by ID
  Future<Commande?> getCommandeById(String commandeId) async {
    final doc = await _commandesRef.doc(commandeId).get();
    if (!doc.exists) return null;
    return Commande.fromFirestore(doc);
  }

  /// Suppression définitive d'une commande par l'admin, peu importe le statut.
  ///
  /// Modèle : la suppression est une simple disparition du tableau de bord.
  /// On ne touche JAMAIS au stock physique du livreur :
  /// - `livree` : les unités sont déjà chez le client, pas chez le livreur.
  /// - `retournee` : les unités sont déjà retournées à l'entrepôt.
  /// - Autres statuts (`enAttente`, `priseEnCharge`, `enCours`,
  ///   `enAttentePaiement`, `tentativeEchouee`, `annulee`, `refusee`) :
  ///   aucun stock n'avait été décrémenté ; le doc disparaît, donc la
  ///   « réservation virtuelle » (calculée par `getQuantiteCommandesEnCours`)
  ///   se libère naturellement.
  ///
  /// Garde-fou comptable : si la commande appartient à un règlement
  /// partenaire (`partnerSettlementId`), la suppression est refusée pour
  /// préserver l'intégrité du règlement.
  ///
  /// Effets : le doc `commandes/{id}` est supprimé, un `activity_log`
  /// `commande_supprimee_definitivement` est écrit, et partenaire/closeuse/
  /// livreur sont notifiés.
  Future<void> deleteCommandePermanently({
    required String commandeId,
    required String adminId,
  }) async {
    final commandeRef = _commandesRef.doc(commandeId);
    final now = DateTime.now();
    Commande? deletedCommande;

    await _firestore.runTransaction((transaction) async {
      final commandeDoc = await transaction.get(commandeRef);
      if (!commandeDoc.exists) {
        throw StateError('Commande introuvable');
      }
      final commande = Commande.fromFirestore(commandeDoc);
      deletedCommande = commande;

      if ((commande.partnerSettlementId ?? '').isNotEmpty) {
        throw StateError(
          'Impossible : cette commande est incluse dans un règlement partenaire. '
          'Détachez-la du règlement (ou supprimez le règlement) d\'abord.',
        );
      }

      transaction.delete(commandeRef);

      transaction.set(
        _logRef.doc(),
        ActivityLog(
          id: '',
          userId: adminId,
          action: 'commande_supprimee_definitivement',
          targetType: 'commande',
          targetId: commandeId,
          details: {
            'previousStatus': commande.status.firestoreValue,
            'partenaireId': commande.partenaireId,
            'livreurId': commande.livreurId ?? '',
            'closeuseId': commande.closeuseId,
            'produit': commande.produitNom,
            'quantity': commande.quantity,
            'clientName': commande.client.name,
          },
          timestamp: now,
        ).toFirestore(),
      );
    });

    final c = deletedCommande;
    if (c == null) return;

    await _notifyUsers(
      userIds: [c.partenaireId, c.closeuseId, c.livreurId],
      title: 'Commande supprimée',
      body: '${c.produitNom} × ${c.quantity} — ${c.client.name} : supprimée définitivement par l\'admin.',
      type: 'commande_supprimee',
      data: {
        'commandeId': commandeId,
        'previousStatus': c.status.firestoreValue,
      },
    );
  }

  // Get commandes by partenaire (real-time)
  Stream<List<Commande>> getCommandesByPartenaire(
    String partenaireId, {
    int? limit,
  }) {
    if (partenaireId.isEmpty) return Stream.value([]);
    Query query = _commandesRef
        .where('partenaireId', isEqualTo: partenaireId)
        .orderBy('createdAt', descending: true);
    if (limit != null && limit > 0) {
      query = query.limit(limit);
    }
    return query
        .snapshots()
        .map((s) => s.docs.map((d) => Commande.fromFirestore(d)).toList());
  }

  // Get commandes by closeuse
  Stream<List<Commande>> getCommandesByCloseuse(
    String closeuseId, {
    int? limit,
  }) {
    if (closeuseId.isEmpty) return Stream.value([]);
    Query query = _commandesRef
        .where('closeuseId', isEqualTo: closeuseId)
        .orderBy('createdAt', descending: true);
    if (limit != null && limit > 0) {
      query = query.limit(limit);
    }
    return query
        .snapshots()
        .map((s) => s.docs.map((d) => Commande.fromFirestore(d)).toList());
  }

  // Get commandes by livreur
  Stream<List<Commande>> getCommandesByLivreur(
    String livreurId, {
    int? limit,
  }) {
    if (livreurId.isEmpty) return Stream.value([]);
    Query query = _commandesRef
        .where('livreurId', isEqualTo: livreurId)
        .orderBy('createdAt', descending: true);
    if (limit != null && limit > 0) {
      query = query.limit(limit);
    }
    return query
        .snapshots()
        .map((s) => s.docs.map((d) => Commande.fromFirestore(d)).toList());
  }

  // Get available commandes by zone (en_attente)
  Stream<List<Commande>> getAvailableCommandesByZone(String zoneId) {
    return _commandesRef
        .where('zoneId', isEqualTo: zoneId)
        .where('status', isEqualTo: CommandeStatus.enAttente.firestoreValue)
        .orderBy('createdAt', descending: false)
        .limit(100)
        .snapshots()
        .map((s) => s.docs.map((d) => Commande.fromFirestore(d)).toList());
  }

  // Get available commandes for multiple zones
  Stream<List<Commande>> getAvailableCommandesByZones(List<String> zoneIds) {
    if (zoneIds.isEmpty) return Stream.value([]);
    // Firestore whereIn limited to 30 items
    final chunks = <List<String>>[];
    for (var i = 0; i < zoneIds.length; i += 30) {
      chunks.add(
        zoneIds.sublist(i, i + 30 > zoneIds.length ? zoneIds.length : i + 30),
      );
    }
    // For simplicity, use first chunk
    return _commandesRef
        .where('zoneId', whereIn: chunks.first)
        .where('status', isEqualTo: CommandeStatus.enAttente.firestoreValue)
        .orderBy('createdAt', descending: false)
        .limit(100)
        .snapshots()
        .map((s) => s.docs.map((d) => Commande.fromFirestore(d)).toList());
  }

  // Get available commandes for a partenaire (livreur sees only his partenaire's orders)
  Stream<List<Commande>> getAvailableCommandesByPartenaire(
    String partenaireId,
  ) {
    if (partenaireId.isEmpty) return Stream.value([]);
    return _commandesRef
        .where('partenaireId', isEqualTo: partenaireId)
        .where('status', isEqualTo: CommandeStatus.enAttente.firestoreValue)
        .orderBy('createdAt', descending: false)
        .limit(100)
        .snapshots()
        .map((s) => s.docs.map((d) => Commande.fromFirestore(d)).toList());
  }

  // Get all commandes (admin)
  Stream<List<Commande>> getAllCommandes() {
    return _commandesRef
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((s) => s.docs.map((d) => Commande.fromFirestore(d)).toList());
  }

  // Get all commandes for finance reconciliation screens.
  Stream<List<Commande>> getAllCommandesForFinances({int limit = 500}) {
    return _commandesRef
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs.map((d) => Commande.fromFirestore(d)).toList());
  }

  Stream<Commande?> streamCommandeById(String commandeId) {
    return _commandesRef.doc(commandeId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return Commande.fromFirestore(doc);
    });
  }

  // Take commande (livreur) - backend transaction + stock reservation.
  Future<bool> takeCommande(String commandeId, String livreurId) async {
    try {
      debugPrint('[CommandeService] takeCommande START: commandeId=$commandeId, livreurId=$livreurId');
      
      // Vérifier si le livreur peut prendre une commande (système anti-fraude)
      debugPrint('[CommandeService] Checking anti-fraude...');
      final peutPrendre = await _antiFraudeService.peutPrendreCommande(livreurId);
      debugPrint('[CommandeService] Anti-fraude result: $peutPrendre');
      
      if (!peutPrendre) {
        // Vérifier si c'est un temps d'attente ou un blocage capacité
        final tempsAttenteInfo = await _antiFraudeService.getTempsAttenteInfo(livreurId);
        if (tempsAttenteInfo['enAttente'] == true) {
          final tempsRestant = tempsAttenteInfo['tempsRestantMinutes'];
          throw StateError('Veuillez attendre encore $tempsRestant minute(s) avant de prendre une nouvelle commande.');
        }
        throw StateError('Vous avez atteint votre limite de commandes actives. Livrez vos commandes en cours pour débloquer votre capacité.');
      }

      debugPrint('[CommandeService] Calling Cloud Function...');
      bool success;
      
      if (kIsWeb) {
        debugPrint('[CommandeService] Using HTTP call (Web)');
        success = await _callTakeCommandeHttp(commandeId, livreurId);
      } else {
        debugPrint('[CommandeService] Using Cloud Functions SDK');
        try {
          final callable = _functions.httpsCallable('takeCommande');
          debugPrint('[CommandeService] Callable created, calling with data...');
          
          final result = await callable.call({
            'commandeId': commandeId,
            'livreurId': livreurId,
          });
          
          debugPrint('[CommandeService] Cloud Function returned: ${result.data}');
          final data = result.data;
          
          if (data is Map) {
            success = data['success'] == true;
          } else {
            debugPrint('[CommandeService] Unexpected data type: ${data.runtimeType}');
            success = false;
          }
        } catch (e) {
          debugPrint('[CommandeService] Cloud Function call failed: $e');
          rethrow;
        }
      }
      
      // Si la prise de commande a réussi, enregistrer pour le système de temps d'attente
      if (success) {
        debugPrint('[CommandeService] Recording commande taken for waiting time system...');
        await _antiFraudeService.enregistrerPriseCommande(livreurId);
      }
      
      debugPrint('[CommandeService] takeCommande END: success=$success');
      return success;
      
    } on FirebaseFunctionsException catch (e) {
      debugPrint('[CommandeService] FirebaseFunctionsException:');
      debugPrint('  Code: ${e.code}');
      debugPrint('  Message: ${e.message}');
      debugPrint('  Details: ${e.details}');
      throw StateError(e.message ?? 'Impossible de prendre la commande');
    } on StateError catch (e) {
      debugPrint('[CommandeService] StateError: ${e.message}');
      rethrow;
    } catch (e, stackTrace) {
      debugPrint('[CommandeService] Unexpected error in takeCommande:');
      debugPrint('  Error: $e');
      debugPrint('  Type: ${e.runtimeType}');
      debugPrint('  StackTrace: $stackTrace');
      throw StateError('Erreur lors de la prise de commande: $e');
    }
  }

  // Web fallback: call Cloud Function via HTTP (cloud_functions Pigeon channel
  // is broken on Flutter web).
  Future<bool> _callTakeCommandeHttp(
    String commandeId,
    String livreurId,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Non connecté');

    final idToken = await user.getIdToken();
    final url = Uri.parse(
      'https://us-central1-express-logistics-pro.cloudfunctions.net/takeCommande',
    );

    final response = await http.post(
      url,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $idToken',
      },
      body: json.encode({
        'data': {
          'commandeId': commandeId,
          'livreurId': livreurId,
        },
      }),
    );

    if (response.statusCode == 200) {
      final body = json.decode(response.body);
      final result = body['result'];
      if (result is Map) {
        return result['success'] == true;
      }
      return false;
    } else {
      String message = 'Erreur serveur (${response.statusCode})';
      try {
        final body = json.decode(response.body);
        final error = body['error'];
        if (error is Map && error['message'] is String) {
          message = error['message'];
        }
      } catch (_) {}
      throw StateError(message);
    }
  }

  // Notify after livreur takes commande (call separately after takeCommande succeeds)
  Future<void> notifyCommandeTaken({
    required String commandeId,
    required Commande commande,
    required String livreurId,
  }) async {
    await _notificationService.sendToMultiple(
      userIds: [commande.partenaireId, commande.closeuseId],
      title: 'Commande prise en charge',
      body:
          '${commande.produitNom} × ${commande.quantity} — Prise en charge par un livreur',
      type: 'commande_prise_en_charge',
      data: {
        'commandeId': commandeId,
        'status': CommandeStatus.priseEnCharge.firestoreValue,
        'livreurId': livreurId,
      },
    );
  }

  // Public updateStatus method for direct status updates
  Future<void> updateStatus({
    required String commandeId,
    required CommandeStatus newStatus,
    required String userId,
    FailureReason? failureReason,
    String? failureComment,
    int? failureQuantity,
    DateTime? scheduledRetryDate,
    String? proofPhotoUrl,
    PaymentStatus? paymentStatus,
  }) {
    return _updateStatus(
      commandeId: commandeId,
      newStatus: newStatus,
      userId: userId,
      failureReason: failureReason,
      failureComment: failureComment,
      failureQuantity: failureQuantity,
      scheduledRetryDate: scheduledRetryDate,
      proofPhotoUrl: proofPhotoUrl,
      paymentStatus: paymentStatus,
    );
  }

  // Update commande status with transition validation and stock side effects.
  // Private: UI must use business methods (startDelivery, markAsDelivered, etc.)
  Future<void> _updateStatus({
    required String commandeId,
    required CommandeStatus newStatus,
    required String userId,
    FailureReason? failureReason,
    String? failureComment,
    int? failureQuantity,
    DateTime? scheduledRetryDate,
    String? proofPhotoUrl,
    PaymentStatus? paymentStatus,
  }) async {
    Commande? commandeBefore;
    final now = DateTime.now();

    await _firestore.runTransaction((transaction) async {
      final commandeRef = _commandesRef.doc(commandeId);
      final commandeDoc = await transaction.get(commandeRef);
      if (!commandeDoc.exists) {
        throw StateError('Commande introuvable');
      }

      final commande = Commande.fromFirestore(commandeDoc);
      commandeBefore = commande;
      _ensureTransitionAllowed(commande.status, newStatus);

      final wasAlreadyDelivered =
          commande.status == CommandeStatus.livree || commande.deliveredAt != null;
      final becomesDelivered =
          newStatus == CommandeStatus.livree && !wasAlreadyDelivered;
      final becomesReturned =
          newStatus == CommandeStatus.retournee &&
          commande.status != CommandeStatus.retournee;
      final becomesCancelled =
          newStatus == CommandeStatus.annulee &&
          commande.status != CommandeStatus.annulee;
      final becomesRefused =
          newStatus == CommandeStatus.refusee &&
          commande.status != CommandeStatus.refusee;
      final becomesReleased =
          newStatus == CommandeStatus.enAttente &&
          commande.status == CommandeStatus.priseEnCharge;
      final hasLivreurStock =
          commande.livreurId != null &&
          (commande.lignes.isNotEmpty || commande.legacyProduitId.isNotEmpty);
      final shouldConsumePhysicalStock =
          hasLivreurStock && (becomesDelivered || becomesReturned);

      // Read stock livreur docs for each product line
      // For legacy orders with empty lignes, use legacy fields
      final effectiveLignes = commande.lignes.isNotEmpty
          ? commande.lignes
          : [LigneCommande(
              produitId: commande.legacyProduitId,
              produitNom: commande.legacyProduitNom,
              produitPhotoUrl: commande.legacyProduitPhotoUrl,
              quantite: commande.legacyQuantity,
              prixUnitaire: commande.legacyQuantity > 0
                  ? commande.legacyPrice / commande.legacyQuantity
                  : commande.legacyPrice,
            )];
      final stockLivreurDocs = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      if (shouldConsumePhysicalStock) {
        for (final ligne in effectiveLignes) {
          final ref = _stockLivreurRef(commande.livreurId!, ligne.produitId);
          final doc = await transaction.get(ref);
          if (!doc.exists) {
            throw StateError('Stock livreur introuvable pour ${ligne.produitNom}');
          }
          stockLivreurDocs[ligne.produitId] = doc;
        }
      }

      final updateData = <String, dynamic>{
        'status': newStatus.firestoreValue,
        'updatedAt': Timestamp.fromDate(now),
      };

      if (failureReason != null) {
        updateData['failureReason'] = failureReason.firestoreValue;
      }
      if (failureComment != null) {
        updateData['failureComment'] = failureComment;
      }
      if (failureQuantity != null) {
        updateData['failureQuantity'] = failureQuantity;
      }
      if (scheduledRetryDate != null) {
        updateData['scheduledRetryDate'] = Timestamp.fromDate(scheduledRetryDate);
      }
      if (proofPhotoUrl != null) {
        updateData['proofPhotoUrl'] = proofPhotoUrl;
      }
      if (paymentStatus != null) {
        updateData['paymentStatus'] = paymentStatus.firestoreValue;
      }
      if (becomesDelivered) {
        updateData['deliveredAt'] = Timestamp.fromDate(now);
      }
      if (becomesCancelled) {
        updateData['cancelledAt'] = Timestamp.fromDate(now);
      }
      if (becomesRefused) {
        updateData['refusedAt'] = Timestamp.fromDate(now);
      }
      if (becomesReleased) {
        updateData['livreurId'] = FieldValue.delete();
        updateData['takenAt'] = FieldValue.delete();
      }

      // Update stock livreur for each product line (only consumption)
      if (stockLivreurDocs.isNotEmpty) {
        for (final ligne in effectiveLignes) {
          final doc = stockLivreurDocs[ligne.produitId];
          if (doc == null) continue;

          final stockData = doc.data() as Map<String, dynamic>;
          var stockPhysique = _intField(stockData, 'quantite');

          if (becomesDelivered) {
            if (stockPhysique < ligne.quantite) {
              throw StateError('Stock livreur physique insuffisant pour ${ligne.produitNom}');
            }
            stockPhysique -= ligne.quantite;
          } else if (becomesReturned) {
            // For returns, failureQuantity applies to the whole commande
            // Distribute proportionally across lignes
            final totalQty = commande.quantity;
            final returnQty = failureQuantity ?? commande.failureQuantity ?? totalQty;
            if (returnQty <= 0) {
              throw StateError('Quantité de retour invalide');
            }
            final ligneReturnQty = totalQty > 0
                ? (ligne.quantite * returnQty / totalQty).round().clamp(0, ligne.quantite)
                : ligne.quantite;
            if (stockPhysique < ligneReturnQty) {
              throw StateError('Stock livreur physique insuffisant pour le retour ${ligne.produitNom}');
            }
            stockPhysique -= ligneReturnQty;
          }

          transaction.update(doc.reference, {
            'quantite': stockPhysique,
            'quantiteReservee': 0, // Réinitialiser la réserve à 0
            'updatedAt': Timestamp.fromDate(now),
          });
        }
      }

      // No credit to gestionnaire or product on cancel/refuse —
      // products stay with livreur, allocation stays "sortie"

      transaction.update(commandeRef, updateData);
      transaction.set(
        _logRef.doc(),
        ActivityLog(
          id: '',
          userId: userId,
          action: 'statut_modifie',
          targetType: 'commande',
          targetId: commandeId,
          details: {
            'oldStatus': commande.status.firestoreValue,
            'newStatus': newStatus.firestoreValue,
            ...?failureReason == null
                ? null
                : {'failureReason': failureReason.firestoreValue},
            ...?failureQuantity == null
                ? null
                : {'failureQuantity': failureQuantity},
          },
          timestamp: now,
        ).toFirestore(),
      );
    });

    final commande = commandeBefore;
    if (commande == null) return;

    // Libère une place dans le cycle anti-fraude du livreur lorsqu'une commande
    // passe à `livree` ou `annulee` (uniquement ces deux statuts décomptent).
    final wasActiveBefore =
        commande.status != CommandeStatus.livree &&
        commande.status != CommandeStatus.annulee;
    final becomesFreeing =
        newStatus == CommandeStatus.livree || newStatus == CommandeStatus.annulee;
    if (wasActiveBefore && becomesFreeing && commande.livreurId != null) {
      unawaited(_antiFraudeService.decrementerCompteurCycle(commande.livreurId!));
    }

    await _notifyStatusChange(
      commande: commande,
      commandeId: commandeId,
      newStatus: newStatus,
      userId: userId,
    );
  }

  Future<void> startDelivery({
    required String commandeId,
    required String userId,
  }) {
    return _updateStatus(
      commandeId: commandeId,
      newStatus: CommandeStatus.enCours,
      userId: userId,
    );
  }

  Future<void> markAsAwaitingPayment({
    required String commandeId,
    required String userId,
  }) {
    return _updateStatus(
      commandeId: commandeId,
      newStatus: CommandeStatus.enAttentePaiement,
      userId: userId,
    );
  }

  // Release commande back to enAttente (livreur cannot reach client)
  Future<void> releaseCommande({
    required String commandeId,
    required String userId,
    required FailureReason failureReason,
    String? failureComment,
  }) {
    return _updateStatus(
      commandeId: commandeId,
      newStatus: CommandeStatus.enAttente,
      userId: userId,
      failureReason: failureReason,
      failureComment: failureComment,
    );
  }

  Future<void> markAsDelivered({
    required String commandeId,
    required String userId,
    required PaymentStatus paymentStatus,
    required Commande commande,
  }) async {
    await _updateStatus(
      commandeId: commandeId,
      newStatus: CommandeStatus.livree,
      userId: userId,
      paymentStatus: paymentStatus,
    );

    // Vérifier le déblocage pour le système anti-fraude
    if (commande.livreurId != null) {
      unawaited(_antiFraudeService.verifierDeblocageApresLivraison(
        livreurId: commande.livreurId!,
        commandeId: commandeId,
      ));
    }
  }

  Future<void> markTentativeEchouee({
    required String commandeId,
    required String userId,
    required FailureReason failureReason,
    required Commande commande,
    String? failureComment,
    int? failureQuantity,
    DateTime? scheduledRetryDate,
  }) async {
    await _updateStatus(
      commandeId: commandeId,
      newStatus: CommandeStatus.tentativeEchouee,
      userId: userId,
      failureReason: failureReason,
      failureComment: failureComment,
      failureQuantity: failureQuantity,
      scheduledRetryDate: scheduledRetryDate,
    );

    // Enregistrer l'action pour le système anti-fraude
    if (commande.livreurId != null) {
      unawaited(_antiFraudeService.enregistrerIndisponible(
        livreurId: commande.livreurId!,
        commandeId: commandeId,
        raison: failureReason,
      ));
    }
  }

  Future<void> markAsRefused({
    required String commandeId,
    required String userId,
    required FailureReason failureReason,
    required Commande commande,
    String? failureComment,
  }) async {
    await _updateStatus(
      commandeId: commandeId,
      newStatus: CommandeStatus.refusee,
      userId: userId,
      failureReason: failureReason,
      failureComment: failureComment,
    );

    // Vérifier le déblocage pour le système anti-fraude (annulation définitive)
    if (commande.livreurId != null) {
      unawaited(_antiFraudeService.verifierDeblocageApresAnnulation(
        livreurId: commande.livreurId!,
        commandeId: commandeId,
      ));
    }
  }

  Future<void> markAsReturned({
    required String commandeId,
    required String userId,
    required Commande commande,
    FailureReason? failureReason,
    String? failureComment,
    int? failureQuantity,
    String? proofPhotoUrl,
  }) async {
    await _updateStatus(
      commandeId: commandeId,
      newStatus: CommandeStatus.retournee,
      userId: userId,
      failureReason: failureReason,
      failureComment: failureComment,
      failureQuantity: failureQuantity,
      proofPhotoUrl: proofPhotoUrl,
    );

    // Vérifier le déblocage pour le système anti-fraude (annulation définitive)
    if (commande.livreurId != null) {
      unawaited(_antiFraudeService.verifierDeblocageApresAnnulation(
        livreurId: commande.livreurId!,
        commandeId: commandeId,
      ));
    }
  }

  // ── Send notifications based on status change ──
  Future<void> _notifyStatusChange({
    required Commande commande,
    required String commandeId,
    required CommandeStatus newStatus,
    required String userId,
  }) async {
    final statusLabel = newStatus.label;
    final produitInfo = '${commande.produitNom} × ${commande.quantity}';

    switch (newStatus) {
      // Livreur took the order → notify partenaire + closeuse
      case CommandeStatus.priseEnCharge:
        await _notificationService.sendToMultiple(
          userIds: [commande.partenaireId, commande.closeuseId],
          title: 'Commande prise en charge',
          body: '$produitInfo — $statusLabel',
          type: 'commande_prise_en_charge',
          data: {'commandeId': commandeId, 'status': newStatus.firestoreValue},
        );
        break;

      // Order in delivery → notify partenaire + closeuse
      case CommandeStatus.enCours:
        await _notificationService.sendToMultiple(
          userIds: [commande.partenaireId, commande.closeuseId],
          title: 'Commande en cours de livraison',
          body: '$produitInfo — En route vers ${commande.client.name}',
          type: 'commande_en_cours',
          data: {'commandeId': commandeId, 'status': newStatus.firestoreValue},
        );
        break;

      // Awaiting payment → notify partenaire + closeuse
      case CommandeStatus.enAttentePaiement:
        await _notificationService.sendToMultiple(
          userIds: [commande.partenaireId, commande.closeuseId],
          title: 'En attente de paiement',
          body: '$produitInfo — Le livreur est chez ${commande.client.name}',
          type: 'commande_attente_paiement',
          data: {'commandeId': commandeId, 'status': newStatus.firestoreValue},
        );
        break;

      // Delivered → notify partenaire + closeuse
      case CommandeStatus.livree:
        await _notificationService.sendToMultiple(
          userIds: [commande.partenaireId, commande.closeuseId],
          title: 'Commande livrée ✓',
          body: '$produitInfo — Livrée à ${commande.client.name}',
          type: 'commande_livree',
          data: {'commandeId': commandeId, 'status': newStatus.firestoreValue},
        );
        break;

      // Failed → notify partenaire + closeuse + admin
      case CommandeStatus.tentativeEchouee:
        final ids = [commande.partenaireId, commande.closeuseId];
        if (commande.livreurId != null) ids.add(commande.livreurId!);
        await _notificationService.sendToMultiple(
          userIds: ids,
          title: 'Tentative de livraison échouée',
          body: '$produitInfo — $statusLabel',
          type: 'commande_echouee',
          data: {'commandeId': commandeId, 'status': newStatus.firestoreValue},
        );
        break;

      // Refused → notify partenaire + closeuse + gestionnaire stock
      case CommandeStatus.refusee:
        final gestionnaireIds = await _userService.getGestionnaireStockIdsByPartenaire(
          commande.partenaireId,
        );
        await _notificationService.sendToMultiple(
          userIds: [commande.partenaireId, commande.closeuseId, ...gestionnaireIds],
          title: 'Commande refusée par le client',
          body: '$produitInfo — Le client a refusé la livraison',
          type: 'commande_refusee',
          data: {'commandeId': commandeId, 'status': newStatus.firestoreValue},
        );
        break;

      // Returned → notify partenaire + closeuse + gestionnaire stock
      case CommandeStatus.retournee:
        final gestionnaireIds = await _userService.getGestionnaireStockIdsByPartenaire(
          commande.partenaireId,
        );
        await _notificationService.sendToMultiple(
          userIds: [commande.partenaireId, commande.closeuseId, ...gestionnaireIds],
          title: 'Commande retournée',
          body: '$produitInfo — $statusLabel',
          type: 'commande_retournee',
          data: {'commandeId': commandeId, 'status': newStatus.firestoreValue},
        );
        break;

      // Cancelled → notify partenaire + closeuse + livreur + gestionnaire stock
      case CommandeStatus.annulee:
        final gestionnaireIds = await _userService.getGestionnaireStockIdsByPartenaire(
          commande.partenaireId,
        );
        final ids = [commande.partenaireId, commande.closeuseId, ...gestionnaireIds];
        if (commande.livreurId != null) ids.add(commande.livreurId!);
        await _notificationService.sendToMultiple(
          userIds: ids,
          title: 'Commande annulée',
          body: '$produitInfo — $statusLabel',
          type: 'commande_annulee',
          data: {'commandeId': commandeId, 'status': newStatus.firestoreValue},
        );
        break;

      case CommandeStatus.enAttente:
        // No notification for initial status
        break;
    }
  }

  // Update payment status
  Future<void> updatePaymentStatus(
    String commandeId,
    PaymentStatus status,
    String userId,
  ) async {
    await _commandesRef.doc(commandeId).update({
      'paymentStatus': status.firestoreValue,
      'updatedAt': Timestamp.fromDate(DateTime.now()),
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: userId,
        action: 'paiement_modifie',
        targetType: 'commande',
        targetId: commandeId,
        details: {'paymentStatus': status.firestoreValue},
        timestamp: DateTime.now(),
      ).toFirestore(),
    );

    final commandeDoc = await _commandesRef.doc(commandeId).get();
    if (commandeDoc.exists) {
      final commande = Commande.fromFirestore(commandeDoc);
      await _notifyUsers(
        userIds: [
          commande.partenaireId,
          commande.closeuseId,
          commande.livreurId,
        ],
        title: 'Paiement mis à jour',
        body: '${commande.produitNom} × ${commande.quantity} — ${status.label}',
        type: 'paiement_mis_a_jour',
        data: {
          'commandeId': commandeId,
          'paymentStatus': status.firestoreValue,
          'status': commande.status.firestoreValue,
        },
      );
    }
  }

  Future<void> markFundsRemittedToPlatform({
    required String commandeId,
    required String userId,
    required String proofPhotoUrl,
  }) async {
    final now = DateTime.now();
    await _commandesRef.doc(commandeId).update({
      'platformRemittanceProofPhotoUrl': proofPhotoUrl,
      'fundsRemittedToPlatformAt': Timestamp.fromDate(now),
      'fundsRemittedToPlatformBy': userId,
      'updatedAt': Timestamp.fromDate(now),
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: userId,
        action: 'fonds_remis_plateforme',
        targetType: 'commande',
        targetId: commandeId,
        timestamp: now,
      ).toFirestore(),
    );

    final commandeDoc = await _commandesRef.doc(commandeId).get();
    if (commandeDoc.exists) {
      final commande = Commande.fromFirestore(commandeDoc);
      final adminIds = await _userService.getUserIdsByRole(UserRole.admin);
      await _notifyUsers(
        userIds: [...adminIds, commande.partenaireId],
        title: 'Fonds remis à la plateforme',
        body:
            '${commande.produitNom} × ${commande.quantity} — Preuve disponible',
        type: 'fonds_remis_plateforme',
        data: {
          'commandeId': commandeId,
          'status': commande.status.firestoreValue,
          'proofPhotoUrl': proofPhotoUrl,
        },
      );
    }
  }

  Future<void> markBulkFundsRemittedToPlatform({
    required List<String> commandeIds,
    required String userId,
    required String proofPhotoUrl,
  }) async {
    final now = DateTime.now();
    final batch = _firestore.batch();

    for (final id in commandeIds) {
      batch.update(_commandesRef.doc(id), {
        'platformRemittanceProofPhotoUrl': proofPhotoUrl,
        'fundsRemittedToPlatformAt': Timestamp.fromDate(now),
        'fundsRemittedToPlatformBy': userId,
        'updatedAt': Timestamp.fromDate(now),
      });
    }

    await batch.commit();

    for (final id in commandeIds) {
      await _logRef.add(
        ActivityLog(
          id: '',
          userId: userId,
          action: 'fonds_remis_plateforme',
          targetType: 'commande',
          targetId: id,
          timestamp: now,
        ).toFirestore(),
      );
    }

    final adminIds = await _userService.getUserIdsByRole(UserRole.admin);
    await _notifyUsers(
      userIds: adminIds,
      title: 'Remise groupée de fonds',
      body: '${commandeIds.length} commande${commandeIds.length > 1 ? 's' : ''} — Preuve disponible',
      type: 'fonds_remis_plateforme',
      data: {
        'commandeIds': commandeIds.join(','),
        'proofPhotoUrl': proofPhotoUrl,
      },
    );
  }

  Future<void> confirmFundsReceivedByPlatform({
    required String commandeId,
    required String userId,
  }) async {
    final now = DateTime.now();
    await _commandesRef.doc(commandeId).update({
      'platformFundsConfirmedAt': Timestamp.fromDate(now),
      'platformFundsConfirmedBy': userId,
      'updatedAt': Timestamp.fromDate(now),
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: userId,
        action: 'fonds_confirmes_plateforme',
        targetType: 'commande',
        targetId: commandeId,
        timestamp: now,
      ).toFirestore(),
    );

    final commandeDoc = await _commandesRef.doc(commandeId).get();
    if (commandeDoc.exists) {
      final commande = Commande.fromFirestore(commandeDoc);
      await _notifyUsers(
        userIds: [
          commande.partenaireId,
          commande.closeuseId,
          commande.livreurId,
        ],
        title: 'Fonds confirmés par la plateforme',
        body: '${commande.produitNom} × ${commande.quantity}',
        type: 'fonds_confirmes_plateforme',
        data: {
          'commandeId': commandeId,
          'status': commande.status.firestoreValue,
        },
      );
    }
  }

  Future<void> confirmWarehouseReturnReceipt({
    required String commandeId,
    required String stockManagerId,
    required String proofPhotoUrl,
    required WarehouseReturnDisposition disposition,
  }) async {
    final now = DateTime.now();
    await _firestore.runTransaction((transaction) async {
      final commandeRef = _commandesRef.doc(commandeId);
      final commandeDoc = await transaction.get(commandeRef);
      if (!commandeDoc.exists) {
        throw StateError('Commande introuvable');
      }

      final commande = Commande.fromFirestore(commandeDoc);
      if (commande.warehouseReturnReceivedAt != null) {
        return;
      }
      if (commande.status != CommandeStatus.retournee) {
        throw StateError('La commande doit être retournée avant réception');
      }

      // For each product line, credit the product stock and gestionnaire allocation
      // For legacy orders with empty lignes, use legacy fields
      final effectiveLignes = commande.lignes.isNotEmpty
          ? commande.lignes
          : [LigneCommande(
              produitId: commande.legacyProduitId,
              produitNom: commande.legacyProduitNom,
              produitPhotoUrl: commande.legacyProduitPhotoUrl,
              quantite: commande.legacyQuantity,
              prixUnitaire: commande.legacyQuantity > 0
                  ? commande.legacyPrice / commande.legacyQuantity
                  : commande.legacyPrice,
            )];
      final totalReturnQty = commande.failureQuantity ?? commande.quantity;
      for (final ligne in effectiveLignes) {
        // Calculate proportional return qty for this line
        final ligneReturnQty = commande.quantity > 0
            ? (ligne.quantite * totalReturnQty / commande.quantity).round().clamp(0, ligne.quantite)
            : ligne.quantite;

        final produitRef = _produitsRef.doc(ligne.produitId);
        final produitDoc = await transaction.get(produitRef);
        if (produitDoc.exists) {
          final produitData = produitDoc.data() as Map<String, dynamic>;
          final field = disposition.inventoryField;
          final currentStock = _intField(produitData, field);
          transaction.update(produitRef, {field: currentStock + ligneReturnQty});
        }

        // Credit gestionnaire allocation (reduce quantiteSortie)
        if (commande.livreurId != null) {
          final stockLivreurRef = _stockLivreurRef(commande.livreurId!, ligne.produitId);
          final stockLivreurDoc = await transaction.get(stockLivreurRef);
          if (stockLivreurDoc.exists) {
            final stockData = stockLivreurDoc.data()!;
            final gestionnaireId = stockData['gestionnaireId'] as String?;
            if (gestionnaireId != null && gestionnaireId.isNotEmpty) {
              final allocRef = _firestore
                  .collection(AppConstants.stockGestionnairesCollection)
                  .doc('${gestionnaireId}_${ligne.produitId}');
              final allocDoc = await transaction.get(allocRef);
              if (allocDoc.exists) {
                final allocData = allocDoc.data() as Map<String, dynamic>;
                final allocSortie = _intField(allocData, 'quantiteSortie');
                final newSortie = allocSortie - ligneReturnQty;
                transaction.update(allocRef, {
                  'quantiteSortie': newSortie < 0 ? 0 : newSortie,
                  'updatedAt': Timestamp.fromDate(now),
                });
              }
            }
          }
        }
      }

      transaction.update(commandeRef, {
        'warehouseReturnReceivedAt': Timestamp.fromDate(now),
        'warehouseReturnReceivedBy': stockManagerId,
        'warehouseReturnProofPhotoUrl': proofPhotoUrl,
        'warehouseReturnDisposition': disposition.firestoreValue,
        'updatedAt': Timestamp.fromDate(now),
      });

      // Log mouvement for each product line
      for (final ligne in effectiveLignes) {
        final ligneReturnQty = commande.quantity > 0
            ? (ligne.quantite * totalReturnQty / commande.quantity).round().clamp(0, ligne.quantite)
            : ligne.quantite;
        transaction.set(_mouvementsRef.doc(), {
          'partenaireId': commande.partenaireId,
          'produitId': ligne.produitId,
          'produitNom': ligne.produitNom,
          'type': TypeMouvementStock.retour.firestoreValue,
          'quantite': ligneReturnQty,
          'commandeId': commandeId,
          'note': commande.failureReason != null
              ? 'Retour confirmé à l\'entrepôt - ${commande.failureReason!.label} - ${disposition.label}'
              : 'Retour confirmé à l\'entrepôt - ${disposition.label}',
          'userId': stockManagerId,
          'createdAt': Timestamp.fromDate(now),
        });
      }
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: stockManagerId,
        action: 'retour_entrepot_recu',
        targetType: 'commande',
        targetId: commandeId,
        details: {'disposition': disposition.firestoreValue},
        timestamp: now,
      ).toFirestore(),
    );

    final commandeDoc = await _commandesRef.doc(commandeId).get();
    if (commandeDoc.exists) {
      final commande = Commande.fromFirestore(commandeDoc);
      await _notifyUsers(
        userIds: [
          commande.partenaireId,
          commande.closeuseId,
          commande.livreurId,
        ],
        title: 'Retour entrepôt confirmé',
        body: '${commande.produitNom} × ${commande.quantity} — ${disposition.label}',
        type: 'retour_entrepot_confirme',
        data: {
          'commandeId': commandeId,
          'status': commande.status.firestoreValue,
          'disposition': disposition.firestoreValue,
        },
      );
    }
  }

  Future<void> markPartnerSettlementCompleted({
    required String commandeId,
    required String userId,
  }) async {
    final now = DateTime.now();
    await _commandesRef.doc(commandeId).update({
      'partnerSettlementAt': Timestamp.fromDate(now),
      'partnerSettlementBy': userId,
      'updatedAt': Timestamp.fromDate(now),
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: userId,
        action: 'reversement_partenaire_effectue',
        targetType: 'commande',
        targetId: commandeId,
        timestamp: now,
      ).toFirestore(),
    );

    final commandeDoc = await _commandesRef.doc(commandeId).get();
    if (commandeDoc.exists) {
      final commande = Commande.fromFirestore(commandeDoc);
      await _notifyUsers(
        userIds: [
          commande.partenaireId,
          commande.closeuseId,
          commande.livreurId,
        ],
        title: 'Reversement partenaire effectué',
        body: '${commande.produitNom} × ${commande.quantity}',
        type: 'reversement_partenaire_effectue',
        data: {
          'commandeId': commandeId,
          'status': commande.status.firestoreValue,
        },
      );
    }
  }

  // Cancel commande
  Future<void> cancelCommande(String commandeId, String userId) async {
    await _updateStatus(
      commandeId: commandeId,
      newStatus: CommandeStatus.annulee,
      userId: userId,
    );
  }

  // ── Champs éditables par rôle ──────────────────────────────────────────────
  static const closeuseEditableFields = {
    'client.name',
    'client.phone',
    'client.phoneSecondary',
    'client.address',
    'client.landmark',
    'note',
    'zoneId',
  };

  static const adminEditableFields = {
    'client.name',
    'client.phone',
    'client.phoneSecondary',
    'client.address',
    'client.landmark',
    'note',
    'zoneId',
    'produitId',
    'produitNom',
    'produitPhotoUrl',
    'quantity',
    'price',
    'deliveryFee',
    'deliveryFeeChargedTo',
    'shippingFee',
    'shippingFeeChargedTo',
    'totalAmount',
  };

  static Set<String> editableFieldsForRole(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return adminEditableFields;
      case UserRole.closeuse:
        return closeuseEditableFields;
      default:
        return const {};
    }
  }

  // Edit commande with audit trail — records before/after per field
  Future<void> editCommande({
    required String commandeId,
    required String userId,
    required UserRole userRole,
    required ClientInfo client,
    required String produitId,
    required String produitNom,
    String? produitPhotoUrl,
    required int quantity,
    required double price,
    required double deliveryFee,
    required DeliveryFeeChargedTo deliveryFeeChargedTo,
    required double shippingFee,
    required DeliveryFeeChargedTo shippingFeeChargedTo,
    required double totalAmount,
    required String zoneId,
    String? note,
  }) async {
    final now = DateTime.now();
    final allowedFields = editableFieldsForRole(userRole);

    // Get current state for diff
    final currentDoc = await _commandesRef.doc(commandeId).get();
    if (!currentDoc.exists) throw StateError('Commande introuvable');
    final current = Commande.fromFirestore(currentDoc);

    // Build new values map
    final newValues = <String, dynamic>{
      'client.name': client.name,
      'client.phone': client.phone,
      'client.phoneSecondary': client.phoneSecondary,
      'client.address': client.address,
      'client.landmark': client.landmark,
      'note': note,
      'zoneId': zoneId,
      'produitId': produitId,
      'produitNom': produitNom,
      'produitPhotoUrl': produitPhotoUrl,
      'quantity': quantity,
      'price': price,
      'deliveryFee': deliveryFee,
      'deliveryFeeChargedTo': deliveryFeeChargedTo.firestoreValue,
      'shippingFee': shippingFee,
      'shippingFeeChargedTo': shippingFeeChargedTo.firestoreValue,
      'totalAmount': totalAmount,
    };

    // Build old values map
    final oldValues = <String, dynamic>{
      'client.name': current.client.name,
      'client.phone': current.client.phone,
      'client.phoneSecondary': current.client.phoneSecondary,
      'client.address': current.client.address,
      'client.landmark': current.client.landmark,
      'note': current.note,
      'zoneId': current.zoneId,
      'produitId': current.produitId,
      'produitNom': current.produitNom,
      'produitPhotoUrl': current.produitPhotoUrl,
      'quantity': current.quantity,
      'price': current.price,
      'deliveryFee': current.deliveryFee,
      'deliveryFeeChargedTo': current.deliveryFeeChargedTo.firestoreValue,
      'shippingFee': current.shippingFee,
      'shippingFeeChargedTo': current.shippingFeeChargedTo.firestoreValue,
      'totalAmount': current.totalAmount,
    };

    // Compute diff — only allowed fields that actually changed
    final changes = <String, Map<String, dynamic>>{};
    for (final field in allowedFields) {
      final oldVal = oldValues[field];
      final newVal = newValues[field];
      if (oldVal != newVal) {
        changes[field] = {'avant': oldVal, 'apres': newVal};
      }
    }

    if (changes.isEmpty) return; // Rien n'a changé

    // Build Firestore update map (only changed + allowed fields)
    final updateMap = <String, dynamic>{'updatedAt': Timestamp.fromDate(now)};
    for (final field in changes.keys) {
      if (field.startsWith('client.')) continue; // handled below
      updateMap[field] = newValues[field];
    }
    // If any client field changed, update the whole client sub-map
    if (changes.keys.any((f) => f.startsWith('client.'))) {
      updateMap['client'] = client.toMap();
    }

    // Also sync the lignes array if product/quantity/price changed
    // (getters prefer lignes over legacy root fields when length > 1).
    // EditCommandeScreen is a single-product editor: when product/qty/price
    // change, replace ALL existing lignes with a single new ligne so the
    // display (which reads from lignes for multi-product) reflects the edit.
    final productFields = {'produitId', 'produitNom', 'produitPhotoUrl', 'quantity', 'price'};
    if (changes.keys.any(productFields.contains) && current.lignes.isNotEmpty) {
      final newLigne = LigneCommande(
        produitId: produitId,
        produitNom: produitNom,
        produitPhotoUrl: produitPhotoUrl,
        quantite: quantity,
        prixUnitaire: quantity > 0 ? price / quantity : price,
      );
      updateMap['lignes'] = [newLigne.toMap()];
    }

    await _commandesRef.doc(commandeId).update(updateMap);

    // Save audit trail in sub-collection
    await _commandesRef.doc(commandeId).collection('modifications').add({
      'userId': userId,
      'userRole': userRole.name,
      'timestamp': Timestamp.fromDate(now),
      'changes': changes,
      'reason': current.hasIssue == true ? current.issueReport : null,
    });

    // Clear issue flag after correction
    if (current.hasIssue == true) {
      await _commandesRef.doc(commandeId).update({
        'hasIssue': false,
        'issueResolvedAt': Timestamp.fromDate(now),
        'issueResolvedBy': userId,
      });
    }

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: userId,
        action: 'commande_modifiee',
        targetType: 'commande',
        targetId: commandeId,
        details: {
          'role': userRole.name,
          'fieldsChanged': changes.keys.toList(),
          'clientName': client.name,
          'zone': zoneId,
        },
        timestamp: now,
      ).toFirestore(),
    );

    final commandeDoc = await _commandesRef.doc(commandeId).get();
    if (commandeDoc.exists) {
      final updated = Commande.fromFirestore(commandeDoc);
      await _notifyUsers(
        userIds: [updated.partenaireId, updated.closeuseId, updated.livreurId],
        title: 'Commande modifiée',
        body:
            '${updated.produitNom} × ${updated.quantity} — Zone ${updated.zoneId}',
        type: 'commande_modifiee',
        data: {
          'commandeId': commandeId,
          'status': updated.status.firestoreValue,
          'zoneId': updated.zoneId,
        },
      );
    }
  }

  // Fetch modification history for a commande
  Stream<List<Map<String, dynamic>>> getModificationHistory(String commandeId) {
    return _commandesRef
        .doc(commandeId)
        .collection('modifications')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => {'id': d.id, ...d.data()}).toList());
  }

  // Report an issue with the commande
  Future<void> reportIssue({
    required String commandeId,
    required String userId,
    required String issueReport,
    String? issueImageUrl,
    bool escalateToAdmin = false,
  }) async {
    final now = DateTime.now();
    final updateData = <String, dynamic>{
      'hasIssue': true,
      'issueReport': issueReport,
      'issueReportedAt': Timestamp.fromDate(now),
      'issueReportedBy': userId,
      'issueEscalatedToAdmin': escalateToAdmin,
      'updatedAt': Timestamp.fromDate(now),
    };
    if (issueImageUrl != null) {
      updateData['issueImageUrl'] = issueImageUrl;
    }
    await _commandesRef.doc(commandeId).update(updateData);

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: userId,
        action: escalateToAdmin ? 'issue_escaladee_admin' : 'issue_signalee',
        targetType: 'commande',
        targetId: commandeId,
        details: {
          'issueReport': issueReport,
          'escalateToAdmin': escalateToAdmin,
        },
        timestamp: now,
      ).toFirestore(),
    );

    final commandeDoc = await _commandesRef.doc(commandeId).get();
    if (commandeDoc.exists) {
      final commande = Commande.fromFirestore(commandeDoc);
      // Notifier la closeuse + l'admin si escalade
      final notifyIds = <String?>[commande.closeuseId];
      if (escalateToAdmin) {
        // Notify admins
        final admins = await UserService().getAdminUserIds();
        notifyIds.addAll(admins);
      }
      await _notifyUsers(
        userIds: notifyIds,
        title: escalateToAdmin
            ? '⚠️ Problème escaladé (intervention admin requise)'
            : 'Problème signalé sur une commande',
        body:
            '${commande.produitNom} × ${commande.quantity} — $issueReport',
        type: escalateToAdmin ? 'issue_escaladee_admin' : 'issue_signalee',
        data: {
          'commandeId': commandeId,
          'status': commande.status.firestoreValue,
        },
      );
    }
  }

  // Get commandes with issues escalated to admin
  Stream<List<Commande>> getEscalatedIssues() {
    return _commandesRef
        .where('hasIssue', isEqualTo: true)
        .where('issueEscalatedToAdmin', isEqualTo: true)
        .snapshots()
        .map((s) => s.docs.map(Commande.fromFirestore).toList());
  }

  // Resolve an issue
  Future<void> resolveIssue({
    required String commandeId,
    required String userId,
  }) async {
    final now = DateTime.now();
    await _commandesRef.doc(commandeId).update({
      'hasIssue': false,
      'issueEscalatedToAdmin': false,
      'issueResolvedAt': Timestamp.fromDate(now),
      'issueResolvedBy': userId,
      'updatedAt': Timestamp.fromDate(now),
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: userId,
        action: 'issue_resolue',
        targetType: 'commande',
        targetId: commandeId,
        timestamp: now,
      ).toFirestore(),
    );
  }

  // Watch commandes count by status for a partenaire (real-time)
  Stream<Map<CommandeStatus, int>> watchStatusCounts(String partenaireId) {
    return _commandesRef
        .where('partenaireId', isEqualTo: partenaireId)
        .snapshots()
        .map((snapshot) {
          final counts = <CommandeStatus, int>{};
          for (final doc in snapshot.docs) {
            final data = doc.data() as Map<String, dynamic>;
            final status = CommandeStatus.fromFirestore(
              data['status'] ?? 'en_attente',
            );
            counts[status] = (counts[status] ?? 0) + 1;
          }
          return counts;
        });
  }

  // Watch today's commandes count (real-time)
  Stream<int> watchTodaysCount({String? partenaireId}) {
    final today = DateTime.now();
    final startOfDay = DateTime(today.year, today.month, today.day);
    var query = _commandesRef.where(
      'createdAt',
      isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay),
    );
    if (partenaireId != null) {
      query = query.where('partenaireId', isEqualTo: partenaireId);
    }
    return query.snapshots().map((s) => s.docs.length);
  }

  // Get livreur's active commandes count
  Future<int> getLivreurActiveCount(String livreurId) async {
    final snapshot = await _commandesRef
        .where('livreurId', isEqualTo: livreurId)
        .where('status', whereIn: activeLivreurStatusValues)
        .get();
    return snapshot.docs.length;
  }
}
