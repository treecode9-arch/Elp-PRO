import 'package:cloud_firestore/cloud_firestore.dart';
import '../config/app_constants.dart';
import '../models/mouvement_stock.dart';
import '../models/enums.dart';
import '../utils/firestore_parsers.dart';

class StockService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference get _mouvementsRef =>
      _firestore.collection(AppConstants.mouvementsStockCollection);

  CollectionReference get _produitsRef =>
      _firestore.collection(AppConstants.produitsCollection);

  // ── Mouvements ─────────────────────────────────────────────────────────────

  Stream<List<MouvementStock>> getMouvementsParProduit(String produitId) {
    return _mouvementsRef
        .where('produitId', isEqualTo: produitId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (s) => s.docs.map((d) => MouvementStock.fromFirestore(d)).toList(),
        );
  }

  Stream<List<MouvementStock>> getMouvementsPartenaire(
    String partenaireId, {
    int limit = 50,
  }) {
    return _mouvementsRef
        .where('partenaireId', isEqualTo: partenaireId)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (s) => s.docs.map((d) => MouvementStock.fromFirestore(d)).toList(),
        );
  }

  /// Enregistre un mouvement ET met à jour le stock en transaction atomique.
  Future<void> enregistrerMouvement({
    required String partenaireId,
    required String produitId,
    required String produitNom,
    required TypeMouvementStock type,
    required int quantite,
    required String userId,
    String? commandeId,
    String? note,
  }) async {
    final now = DateTime.now();
    final produitRef = _produitsRef.doc(produitId);

    await _firestore.runTransaction((transaction) async {
      final produitDoc = await transaction.get(produitRef);
      if (!produitDoc.exists) return;

      final current =
          (produitDoc.data() as Map<String, dynamic>)['stockDisponible']
              as int? ??
          0;

      final int nouveauStock;
      switch (type) {
        case TypeMouvementStock.entree:
          nouveauStock = current + quantite;
          break;
        case TypeMouvementStock.sortie:
          nouveauStock = (current - quantite).clamp(0, current);
          break;
        case TypeMouvementStock.retour:
          nouveauStock = current + quantite;
          break;
        case TypeMouvementStock.ajustement:
          nouveauStock = quantite; // quantite = valeur absolue souhaitée
          break;
      }

      transaction.update(produitRef, {'stockDisponible': nouveauStock});
    });

    await _mouvementsRef.add({
      'partenaireId': partenaireId,
      'produitId': produitId,
      'produitNom': produitNom,
      'type': type.firestoreValue,
      'quantite': quantite,
      'commandeId': commandeId,
      'note': note,
      'userId': userId,
      'createdAt': Timestamp.fromDate(now),
    });
  }

  // ── Calculs financiers ─────────────────────────────────────────────────────

  /// Flux temps réel des frais de stockage hebdomadaires d'un partenaire.
  Stream<Map<String, double>> watchFreisStockageHebdo({
    required String partenaireId,
    required double pourcentage,
    required DateTime debutSemaine,
    required DateTime finSemaine,
  }) {
    return _firestore
        .collection(AppConstants.commandesCollection)
        .where('partenaireId', isEqualTo: partenaireId)
        .where('status', isEqualTo: 'livree')
        .where(
          'deliveredAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(debutSemaine),
        )
        .where(
          'deliveredAt',
          isLessThanOrEqualTo: Timestamp.fromDate(finSemaine),
        )
        .snapshots()
        .map((snapshot) {
          double caTotal = 0;
          for (final doc in snapshot.docs) {
            final data = doc.data();
            final price = parseFirestoreDouble(data['price']);
            final qty = parseFirestoreInt(data['quantity']);
            caTotal += price * qty;
          }
          final frais = caTotal * (pourcentage / 100);
          return {
            'caTotal': caTotal,
            'pourcentage': pourcentage,
            'fraisStockage': frais,
            'netPartenaire': caTotal - frais,
          };
        });
  }

  /// Flux temps réel du net livreur sur une période.
  Stream<Map<String, double>> watchNetLivreur({
    required String livreurId,
    required DateTime debut,
    required DateTime fin,
  }) {
    return _firestore
        .collection(AppConstants.commandesCollection)
        .where('livreurId', isEqualTo: livreurId)
        .where('status', isEqualTo: 'livree')
        .where('deliveredAt', isGreaterThanOrEqualTo: Timestamp.fromDate(debut))
        .where('deliveredAt', isLessThanOrEqualTo: Timestamp.fromDate(fin))
        .snapshots()
        .map((snapshot) {
          double totalDeliveryFees = 0;
          int nbLivraisons = 0;
          for (final doc in snapshot.docs) {
            final data = doc.data();
            totalDeliveryFees += parseFirestoreDouble(data['deliveryFee']);
            nbLivraisons++;
          }
          const double commissionELP = 0.10;
          final netLivreur = totalDeliveryFees * (1 - commissionELP);
          final commissionMontant = totalDeliveryFees * commissionELP;
          return {
            'nbLivraisons': nbLivraisons.toDouble(),
            'totalDeliveryFees': totalDeliveryFees,
            'commissionELP': commissionMontant,
            'netLivreur': netLivreur,
          };
        });
  }
}
