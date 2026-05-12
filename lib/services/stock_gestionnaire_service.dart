import 'package:cloud_firestore/cloud_firestore.dart';
import '../config/app_constants.dart';
import '../models/stock_gestionnaire.dart';
import '../models/activity_log.dart';
import '../utils/firestore_parsers.dart';

class StockGestionnaireService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference get _stockRef =>
      _firestore.collection(AppConstants.stockGestionnairesCollection);

  CollectionReference get _produitsRef =>
      _firestore.collection(AppConstants.produitsCollection);

  CollectionReference get _logRef =>
      _firestore.collection(AppConstants.activityLogCollection);

  // ── Lecture ────────────────────────────────────────────────────────────────

  /// Stream of stock allocations for a specific gestionnaire filtered by partenaire.
  Stream<List<StockGestionnaire>> getStockGestionnaire(
    String gestionnaireId, {
    String? partenaireId,
  }) {
    Query query = _stockRef.where('gestionnaireId', isEqualTo: gestionnaireId);
    if (partenaireId != null && partenaireId.isNotEmpty) {
      query = query.where('partenaireId', isEqualTo: partenaireId);
    }
    return query.snapshots().map(
          (s) => s.docs
              .map((d) => StockGestionnaire.fromFirestore(d))
              .where((s) => !s.isProduitDeleted)
              .toList(),
        );
  }

  /// Stream of stock allocations for all gestionnaires of a partenaire (admin view).
  Stream<List<StockGestionnaire>> getStockPartenaire(String partenaireId) {
    return _stockRef
        .where('partenaireId', isEqualTo: partenaireId)
        .snapshots()
        .map(
          (s) => s.docs
              .map((d) => StockGestionnaire.fromFirestore(d))
              .where((s) => !s.isProduitDeleted)
              .toList(),
        );
  }

  /// Get all allocations for a specific product (to check total allocated).
  Future<List<StockGestionnaire>> getAllocationsForProduit(String produitId) async {
    final snapshot = await _stockRef
        .where('produitId', isEqualTo: produitId)
        .get();
    return snapshot.docs.map((d) => StockGestionnaire.fromFirestore(d)).toList();
  }

  /// Get total allocated quantity for a product across all gestionnaires.
  Future<int> getTotalAllocated(String produitId) async {
    final allocations = await getAllocationsForProduit(produitId);
    return allocations.fold<int>(0, (sum, a) => sum + a.quantiteAllouee);
  }

  /// Get a single allocation for a gestionnaire + produit.
  Future<StockGestionnaire?> getAllocation(String gestionnaireId, String produitId) async {
    final doc = await _stockRef
        .doc(StockGestionnaire.docId(gestionnaireId: gestionnaireId, produitId: produitId))
        .get();
    if (!doc.exists) return null;
    return StockGestionnaire.fromFirestore(doc);
  }

  // ── Allocation ─────────────────────────────────────────────────────────────

  /// Allocate stock to a gestionnaire for a product.
  ///
  /// Modèle: le stock alloué au gestionnaire représente le stock physique qui
  /// lui est confié. Lorsqu'on alloue, on débite `produits.stockDisponible`
  /// (le stock non-alloué de l'entrepôt). Si on réduit l'allocation, le reliquat
  /// est recrédité à l'entrepôt. On ne peut pas réduire l'allocation en dessous
  /// de ce que le gestionnaire a déjà distribué aux livreurs (`quantiteSortie`).
  Future<void> allocateStock({
    required String gestionnaireId,
    required String partenaireId,
    required String produitId,
    required String produitNom,
    String produitPhotoUrl = '',
    required int quantite,
    required String adminId,
  }) async {
    if (quantite < 0) {
      throw Exception('La quantité allouée ne peut pas être négative');
    }
    final now = DateTime.now();
    final docId = StockGestionnaire.docId(gestionnaireId: gestionnaireId, produitId: produitId);
    final allocRef = _stockRef.doc(docId);
    final produitRef = _produitsRef.doc(produitId);

    await _firestore.runTransaction((transaction) async {
      final produitDoc = await transaction.get(produitRef);
      if (!produitDoc.exists) {
        throw Exception('Produit introuvable');
      }
      final produitData = produitDoc.data() as Map<String, dynamic>;
      final stockDisponible = parseFirestoreInt(produitData['stockDisponible']);

      final existingDoc = await transaction.get(allocRef);
      int currentAllouee = 0;
      int currentSortie = 0;
      if (existingDoc.exists) {
        final data = existingDoc.data() as Map<String, dynamic>;
        currentAllouee = parseFirestoreInt(data['quantiteAllouee']);
        currentSortie = parseFirestoreInt(data['quantiteSortie']);
      }

      // On ne peut pas réduire l'allocation sous la quantité déjà sortie
      // vers les livreurs (sinon `allouee - sortie` deviendrait négatif).
      if (quantite < currentSortie) {
        throw Exception(
          'Impossible de réduire l\'allocation à $quantite : le gestionnaire '
          'a déjà distribué $currentSortie unités aux livreurs.',
        );
      }

      // Delta positif = l'admin donne plus → débiter l'entrepôt.
      // Delta négatif = l'admin reprend → recréditer l'entrepôt.
      final delta = quantite - currentAllouee;
      if (delta > 0 && delta > stockDisponible) {
        throw Exception('Stock entrepôt insuffisant. Disponible: $stockDisponible unités');
      }

      if (delta != 0) {
        transaction.update(produitRef, {
          'stockDisponible': stockDisponible - delta,
        });
      }

      if (existingDoc.exists) {
        transaction.update(allocRef, {
          'quantiteAllouee': quantite,
          'updatedAt': Timestamp.fromDate(now),
        });
      } else {
        transaction.set(allocRef, StockGestionnaire(
          id: docId,
          gestionnaireId: gestionnaireId,
          partenaireId: partenaireId,
          produitId: produitId,
          produitNom: produitNom,
          produitPhotoUrl: produitPhotoUrl,
          quantiteAllouee: quantite,
          updatedAt: now,
        ).toFirestore());
      }
    });

    // Activity log
    await _logRef.add(ActivityLog(
      id: '',
      userId: adminId,
      action: 'stock_alloue_gestionnaire',
      targetType: 'stock_gestionnaire',
      targetId: produitId,
      details: {
        'gestionnaireId': gestionnaireId,
        'produitNom': produitNom,
        'quantite': quantite,
      },
      timestamp: now,
    ).toFirestore());
  }

  // ── Mouvement de stock (sortie pour livreur) ──────────────────────────────

  /// Record a stock movement (distribution to livreur).
  /// Decrements the gestionnaire's available stock and the product's total stock.
  Future<void> recordMouvement({
    required String gestionnaireId,
    required String produitId,
    required int quantite,
    required String typeMouvement, // 'sortie' or 'entree'
    required String motif,
  }) async {
    final docId = StockGestionnaire.docId(gestionnaireId: gestionnaireId, produitId: produitId);
    final now = DateTime.now();

    final batch = _firestore.batch();

    final stockDoc = await _stockRef.doc(docId).get();
    if (!stockDoc.exists) {
      throw Exception('Allocation introuvable pour ce produit');
    }

    final stockData = stockDoc.data() as Map<String, dynamic>;
    final quantiteAllouee = parseFirestoreInt(stockData['quantiteAllouee']);
    final quantiteSortie = parseFirestoreInt(stockData['quantiteSortie']);

    if (typeMouvement == 'sortie') {
      final disponible = quantiteAllouee - quantiteSortie;
      if (disponible < quantite) {
        throw Exception('Stock insuffisant. Disponible: $disponible unités');
      }
      // Le stock physique est déjà chez le gestionnaire (débit de l'entrepôt
      // effectué à l'allocation). Ici on marque seulement qu'il est sorti
      // vers un livreur.
      batch.update(stockDoc.reference, {
        'quantiteSortie': quantiteSortie + quantite,
        'updatedAt': Timestamp.fromDate(now),
      });
    } else {
      // entree — retour depuis un livreur dans l'allocation du gestionnaire.
      batch.update(stockDoc.reference, {
        'quantiteSortie': (quantiteSortie - quantite).clamp(0, quantiteAllouee),
        'updatedAt': Timestamp.fromDate(now),
      });
    }

    // Log mouvement
    batch.set(_firestore.collection(AppConstants.mouvementsStockCollection).doc(), {
      'gestionnaireId': gestionnaireId,
      'produitId': produitId,
      'type': typeMouvement,
      'quantite': quantite,
      'motif': motif,
      'timestamp': Timestamp.fromDate(now),
    });

    await batch.commit();
  }

  // ── Transfert entre gestionnaires ──────────────────────────────────────────

  /// Transfer stock allocation from one gestionnaire to another.
  Future<void> transferStock({
    required String fromGestionnaireId,
    required String toGestionnaireId,
    required String partenaireId,
    required String produitId,
    required String produitNom,
    required int quantite,
    required String adminId,
  }) async {
    final now = DateTime.now();
    final batch = _firestore.batch();

    // Decrement source
    final fromDocId = StockGestionnaire.docId(gestionnaireId: fromGestionnaireId, produitId: produitId);
    final fromDoc = await _stockRef.doc(fromDocId).get();
    if (!fromDoc.exists) {
      throw Exception('Allocation source introuvable');
    }
    final fromData = fromDoc.data() as Map<String, dynamic>;
    final fromAllouee = parseFirestoreInt(fromData['quantiteAllouee']);
    final fromSortie = parseFirestoreInt(fromData['quantiteSortie']);
    final fromDisponible = fromAllouee - fromSortie;

    if (fromDisponible < quantite) {
      throw Exception('Stock source insuffisant. Disponible: $fromDisponible');
    }

    batch.update(fromDoc.reference, {
      'quantiteAllouee': fromAllouee - quantite,
      'updatedAt': Timestamp.fromDate(now),
    });

    // Increment destination
    final toDocId = StockGestionnaire.docId(gestionnaireId: toGestionnaireId, produitId: produitId);
    final toDoc = await _stockRef.doc(toDocId).get();

    if (toDoc.exists) {
      final toData = toDoc.data() as Map<String, dynamic>;
      final toAllouee = parseFirestoreInt(toData['quantiteAllouee']);
      batch.update(toDoc.reference, {
        'quantiteAllouee': toAllouee + quantite,
        'updatedAt': Timestamp.fromDate(now),
      });
    } else {
      batch.set(toDoc.reference, StockGestionnaire(
        id: toDocId,
        gestionnaireId: toGestionnaireId,
        partenaireId: partenaireId,
        produitId: produitId,
        produitNom: produitNom,
        quantiteAllouee: quantite,
        updatedAt: now,
      ).toFirestore());
    }

    // Activity log
    batch.set(_logRef.doc(), ActivityLog(
      id: '',
      userId: adminId,
      action: 'stock_transfere_gestionnaire',
      targetType: 'stock_gestionnaire',
      targetId: produitId,
      details: {
        'fromGestionnaireId': fromGestionnaireId,
        'toGestionnaireId': toGestionnaireId,
        'produitNom': produitNom,
        'quantite': quantite,
      },
      timestamp: now,
    ).toFirestore());

    await batch.commit();
  }

  // ── Suppression allocation ─────────────────────────────────────────────────

  /// Remove a gestionnaire's allocation for a product.
  Future<void> removeAllocation({
    required String gestionnaireId,
    required String produitId,
    required String adminId,
  }) async {
    final docId = StockGestionnaire.docId(gestionnaireId: gestionnaireId, produitId: produitId);
    final now = DateTime.now();

    await _stockRef.doc(docId).delete();

    await _logRef.add(ActivityLog(
      id: '',
      userId: adminId,
      action: 'allocation_retiree_gestionnaire',
      targetType: 'stock_gestionnaire',
      targetId: produitId,
      details: {'gestionnaireId': gestionnaireId},
      timestamp: now,
    ).toFirestore());
  }
}
