import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../config/app_constants.dart';
import '../models/produit_catalogue.dart';
import '../models/activity_log.dart';
import 'storage_service.dart';
import 'notification_service.dart';
import 'partenaire_service.dart';
import 'user_service.dart';
import '../models/enums.dart';

class CatalogueService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference get _produitsRef =>
      _firestore.collection(AppConstants.produitsCollection);

  CollectionReference get _logRef =>
      _firestore.collection(AppConstants.activityLogCollection);

  // ── Lecture ────────────────────────────────────────────────────────────────

  Stream<List<ProduitCatalogue>> getProduitsPartenaire(String partenaireId) {
    return _produitsRef
        .where('partenaireId', isEqualTo: partenaireId)
        .where('isActive', isEqualTo: true)
        .orderBy('nom')
        .snapshots()
        .map(
          (s) => s.docs
              .map((d) => ProduitCatalogue.fromFirestore(d))
              .where((p) => !p.isDeleted && !p.pendingApproval)
              .toList(),
        );
  }

  Stream<List<ProduitCatalogue>> getTousProduits(String partenaireId) {
    return _produitsRef
        .where('partenaireId', isEqualTo: partenaireId)
        .orderBy('nom')
        .snapshots()
        .map(
          (s) => s.docs
              .map((d) => ProduitCatalogue.fromFirestore(d))
              .where((p) => !p.isDeleted)
              .toList(),
        );
  }

  Stream<List<ProduitCatalogue>> getProduitsEnAlerte(String partenaireId) {
    return _produitsRef
        .where('partenaireId', isEqualTo: partenaireId)
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((d) => ProduitCatalogue.fromFirestore(d))
              .where((p) => !p.isDeleted && p.estEnRuptureAlerte)
              .toList(),
        );
  }

  Future<ProduitCatalogue?> getProduitById(String produitId) async {
    final doc = await _produitsRef.doc(produitId).get();
    if (!doc.exists) return null;
    return ProduitCatalogue.fromFirestore(doc);
  }

  Stream<ProduitCatalogue?> watchProduitById(String produitId) {
    return _produitsRef
        .doc(produitId)
        .snapshots()
        .map((doc) => doc.exists ? ProduitCatalogue.fromFirestore(doc) : null);
  }

  // ── Création ───────────────────────────────────────────────────────────────

  Future<String> createProduit({
    required ProduitCatalogue produit,
    Uint8List? photoBytes,
    String? photoFileName,
    required String adminId,
  }) async {
    String? photoUrl;

    if (photoBytes != null && photoFileName != null) {
      photoUrl = await StorageService.uploadImage(
        photoBytes,
        fileName: photoFileName,
      );
    }

    final data = produit.copyWith(photoUrl: photoUrl).toFirestore();
    final docRef = await _produitsRef.add(data);

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: adminId,
        action: 'produit_cree',
        targetType: 'produit_catalogue',
        targetId: docRef.id,
        details: {'nom': produit.nom, 'partenaireId': produit.partenaireId},
        timestamp: DateTime.now(),
      ).toFirestore(),
    );

    return docRef.id;
  }

  // ── Mise à jour ────────────────────────────────────────────────────────────

  Future<void> updateProduit({
    required String produitId,
    required Map<String, dynamic> data,
    Uint8List? photoBytes,
    String? photoFileName,
    String? partenaireId,
  }) async {
    if (photoBytes != null && photoFileName != null) {
      final photoUrl = await StorageService.uploadImage(
        photoBytes,
        fileName: photoFileName,
      );
      data['photoUrl'] = photoUrl;
    }
    await _produitsRef.doc(produitId).update(data);
  }

  Future<void> toggleActif(String produitId, bool isActive) async {
    await _produitsRef.doc(produitId).update({'isActive': isActive});
  }

  // ── Suppression (soft-delete) ──────────────────────────────────────────────

  Future<void> deleteProduit({
    required String produitId,
    required String partenaireId,
    required String adminId,
    required String produitNom,
  }) async {
    final now = DateTime.now();

    // 1. Soft-delete the product (mark isDeleted instead of removing)
    await _produitsRef.doc(produitId).update({
      'isActive': false,
      'isDeleted': true,
      'deletedAt': Timestamp.fromDate(now),
    });

    // 1b. Mark isProduitDeleted on all stock_livreurs entries for this product
    final stockSnapshot = await _firestore
        .collection(AppConstants.stockLivreursCollection)
        .where('produitId', isEqualTo: produitId)
        .get();
    final stockBatch = _firestore.batch();
    for (final doc in stockSnapshot.docs) {
      stockBatch.update(doc.reference, {
        'isProduitDeleted': true,
        'updatedAt': Timestamp.fromDate(now),
      });
    }
    await stockBatch.commit();

    // 1c. Mark isProduitDeleted on all stock_gestionnaires entries for this product
    try {
      final gestStockSnapshot = await _firestore
          .collection(AppConstants.stockGestionnairesCollection)
          .where('produitId', isEqualTo: produitId)
          .get();
      if (gestStockSnapshot.docs.isNotEmpty) {
        final gestBatch = _firestore.batch();
        for (final doc in gestStockSnapshot.docs) {
          gestBatch.update(doc.reference, {
            'isProduitDeleted': true,
            'updatedAt': Timestamp.fromDate(now),
          });
        }
        await gestBatch.commit();
      }
    } catch (_) {
      // Non-critical: UI cross-references catalogue to filter deleted products
    }

    // 2. Notify all affected users
    final notificationService = NotificationService();
    final recipientIds = <String>{};

    // Livreurs who have stock for this product (reuse snapshot)
    for (final doc in stockSnapshot.docs) {
      final data = doc.data() as Map<String, dynamic>;
      final livreurId = data['livreurId'] as String? ?? '';
      if (livreurId.isNotEmpty) recipientIds.add(livreurId);
    }

    // Closeuses who have active commandes with this product
    final commandeSnapshot = await _firestore
        .collection(AppConstants.commandesCollection)
        .where('produitId', isEqualTo: produitId)
        .where('status', whereIn: ['en_attente', 'prise_en_charge', 'en_cours'])
        .get();
    for (final doc in commandeSnapshot.docs) {
      final data = doc.data() as Map<String, dynamic>;
      final closeuseId = data['closeuseId'] as String? ?? '';
      final livreurId = data['livreurId'] as String? ?? '';
      if (closeuseId.isNotEmpty) recipientIds.add(closeuseId);
      if (livreurId.isNotEmpty) recipientIds.add(livreurId);
    }

    // Partenaire
    recipientIds.add(partenaireId);

    // Send notification to all
    if (recipientIds.isNotEmpty) {
      await notificationService.sendToMultiple(
        userIds: recipientIds.toList(),
        title: 'Produit supprimé',
        body: '$produitNom a été supprimé du catalogue par l\'admin et ne sera plus disponible dans 30 secondes.',
        type: 'produit_supprime',
        data: {
          'produitId': produitId,
          'partenaireId': partenaireId,
          'produitNom': produitNom,
        },
      );
    }

    // 3. Activity log
    await _logRef.add(ActivityLog(
      id: '',
      userId: adminId,
      action: 'produit_supprime',
      targetType: 'produit_catalogue',
      targetId: produitId,
      details: {'nom': produitNom, 'partenaireId': partenaireId},
      timestamp: now,
    ).toFirestore());

    // 4. Schedule hard cleanup via Cloud Function
    try {
      await _firestore.collection('product_cleanup_tasks').add({
        'produitId': produitId,
        'partenaireId': partenaireId,
        'produitNom': produitNom,
        'adminId': adminId,
        'scheduledAt': Timestamp.fromDate(now.add(const Duration(seconds: 35))),
        'status': 'pending',
        'createdAt': Timestamp.fromDate(now),
      });
    } catch (_) {
      // Non-critical: cleanup can be retried manually
    }
  }

  // ── Mise à jour stock directe (ajustement gestionnaire) ───────────────────

  Future<void> ajusterStock({
    required String produitId,
    required int nouvelleQuantite,
  }) async {
    await _produitsRef.doc(produitId).update({
      'stockDisponible': nouvelleQuantite,
    });
  }

  /// Incrémenter le stock en transaction (entrée marchandise).
  Future<void> incrementerStock({
    required String produitId,
    required int quantite,
  }) async {
    final produitRef = _produitsRef.doc(produitId);
    await _firestore.runTransaction((transaction) async {
      final doc = await transaction.get(produitRef);
      if (!doc.exists) return;
      final current =
          (doc.data() as Map<String, dynamic>)['stockDisponible'] as int? ?? 0;
      transaction.update(produitRef, {'stockDisponible': current + quantite});
    });
  }

  /// Décrémenter le stock en transaction (sortie/expédition).
  /// Retourne false si stock insuffisant.
  Future<bool> decrementerStock({
    required String produitId,
    required int quantite,
  }) async {
    final produitRef = _produitsRef.doc(produitId);
    return _firestore.runTransaction<bool>((transaction) async {
      final doc = await transaction.get(produitRef);
      if (!doc.exists) return false;
      final current =
          (doc.data() as Map<String, dynamic>)['stockDisponible'] as int? ?? 0;
      if (current < quantite) return false;
      transaction.update(produitRef, {'stockDisponible': current - quantite});
      return true;
    });
  }

  // ── Soumission produit par partenaire (en attente de validation) ───────────

  Future<String> createProduitByPartenaire({
    required ProduitCatalogue produit,
    Uint8List? photoBytes,
    String? photoFileName,
    required String partenaireId,
  }) async {
    String? photoUrl;
    if (photoBytes != null && photoFileName != null) {
      photoUrl = await StorageService.uploadImage(
        photoBytes,
        fileName: photoFileName,
      );
    }

    final data = produit
        .copyWith(
          photoUrl: photoUrl,
          pendingApproval: true,
          isActive: false,
        )
        .toFirestore();
    final docRef = await _produitsRef.add(data);

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: partenaireId,
        action: 'produit_soumis_partenaire',
        targetType: 'produit_catalogue',
        targetId: docRef.id,
        details: {'nom': produit.nom, 'partenaireId': produit.partenaireId},
        timestamp: DateTime.now(),
      ).toFirestore(),
    );

    // Notify admins
    final adminIds = await UserService().getUserIdsByRole(UserRole.admin);
    if (adminIds.isNotEmpty) {
      String partenaireName = 'un partenaire';
      try {
        final p = await PartenaireService().getPartenaireById(produit.partenaireId);
        if (p != null) partenaireName = p.name;
      } catch (_) {}
      await NotificationService().sendToMultiple(
        userIds: adminIds,
        title: 'Nouveau produit à valider',
        body: '${produit.nom} proposé par $partenaireName',
        type: 'produit_en_attente',
        data: {
          'produitId': docRef.id,
          'partenaireId': produit.partenaireId,
        },
      );
    }

    return docRef.id;
  }

  Stream<List<ProduitCatalogue>> getProduitsPendingApproval() {
    return _produitsRef
        .where('pendingApproval', isEqualTo: true)
        .where('isDeleted', isEqualTo: false)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (s) => s.docs
              .map((d) => ProduitCatalogue.fromFirestore(d))
              .toList(),
        );
  }

  Future<void> approveProduit({
    required String produitId,
    required String adminId,
  }) async {
    await _produitsRef.doc(produitId).update({
      'pendingApproval': false,
      'isActive': true,
      'rejectionReason': null,
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: adminId,
        action: 'produit_approuve',
        targetType: 'produit_catalogue',
        targetId: produitId,
        timestamp: DateTime.now(),
      ).toFirestore(),
    );

    final doc = await _produitsRef.doc(produitId).get();
    if (doc.exists) {
      final produit = ProduitCatalogue.fromFirestore(doc);
      final recipients = <String>{produit.createdBy};
      // Also notify partenaire users
      final partenaireUsers = await UserService().getUserIdsByPartenaire(produit.partenaireId);
      recipients.addAll(partenaireUsers);
      await NotificationService().sendToMultiple(
        userIds: recipients.toList(),
        title: 'Produit approuvé ✓',
        body: '${produit.nom} a été approuvé et ajouté au catalogue',
        type: 'produit_approuve',
        data: {'produitId': produitId, 'partenaireId': produit.partenaireId},
      );
    }
  }

  Future<void> rejectProduit({
    required String produitId,
    required String adminId,
    required String reason,
  }) async {
    await _produitsRef.doc(produitId).update({
      'pendingApproval': false,
      'isActive': false,
      'rejectionReason': reason,
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: adminId,
        action: 'produit_rejete',
        targetType: 'produit_catalogue',
        targetId: produitId,
        details: {'reason': reason},
        timestamp: DateTime.now(),
      ).toFirestore(),
    );

    final doc = await _produitsRef.doc(produitId).get();
    if (doc.exists) {
      final produit = ProduitCatalogue.fromFirestore(doc);
      final recipients = <String>{produit.createdBy};
      final partenaireUsers = await UserService().getUserIdsByPartenaire(produit.partenaireId);
      recipients.addAll(partenaireUsers);
      await NotificationService().sendToMultiple(
        userIds: recipients.toList(),
        title: 'Produit refusé',
        body: '${produit.nom} a été refusé : $reason',
        type: 'produit_rejete',
        data: {'produitId': produitId, 'reason': reason, 'partenaireId': produit.partenaireId},
      );
    }
  }
}
