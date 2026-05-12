import 'package:cloud_firestore/cloud_firestore.dart';
import '../config/app_constants.dart';
import '../models/activity_log.dart';
import '../models/partner_settlement.dart';

class PartnerSettlementService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference get _settlementsRef =>
      _firestore.collection(AppConstants.partnerSettlementsCollection);

  CollectionReference get _commandesRef =>
      _firestore.collection(AppConstants.commandesCollection);

  CollectionReference get _logRef =>
      _firestore.collection(AppConstants.activityLogCollection);

  Stream<List<PartnerSettlement>> watchSettlementsByPartenaire(
    String partenaireId,
  ) {
    if (partenaireId.isEmpty) return Stream.value(const []);
    return _settlementsRef
        .where('partenaireId', isEqualTo: partenaireId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (s) => s.docs.map((d) => PartnerSettlement.fromFirestore(d)).toList(),
        );
  }

  Stream<PartnerSettlement?> streamSettlementById(String settlementId) {
    if (settlementId.isEmpty) return Stream.value(null);
    return _settlementsRef.doc(settlementId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return PartnerSettlement.fromFirestore(doc);
    });
  }

  Future<String> createPartnerSettlement({
    required String partenaireId,
    required String partenaireName,
    required String createdBy,
    required String periodFilter,
    required DateTime periodStartAt,
    required DateTime periodEndAt,
    required List<String> commandeIds,
    required int deliveredCount,
    required double totalRecettes,
    required double totalShippingFees,
    required double totalStorageFees,
    required double netAmount,
    required String proofPhotoUrl,
  }) async {
    final now = DateTime.now();
    final settlement = PartnerSettlement(
      id: '',
      partenaireId: partenaireId,
      partenaireName: partenaireName,
      periodFilter: periodFilter,
      periodStartAt: periodStartAt,
      periodEndAt: periodEndAt,
      commandeIds: commandeIds,
      deliveredCount: deliveredCount,
      totalRecettes: totalRecettes,
      totalShippingFees: totalShippingFees,
      totalStorageFees: totalStorageFees,
      netAmount: netAmount,
      proofPhotoUrl: proofPhotoUrl,
      createdAt: now,
      createdBy: createdBy,
    );

    final settlementRef = _settlementsRef.doc();
    final batch = _firestore.batch();
    batch.set(settlementRef, settlement.toFirestore());

    for (final commandeId in commandeIds) {
      batch.update(_commandesRef.doc(commandeId), {
        'partnerSettlementId': settlementRef.id,
        'partnerSettlementAt': Timestamp.fromDate(now),
        'partnerSettlementBy': createdBy,
        'paymentStatus': 'remis',
        'updatedAt': Timestamp.fromDate(now),
      });
    }

    batch.set(
      _logRef.doc(),
      ActivityLog(
        id: '',
        userId: createdBy,
        action: 'reversement_partenaire_groupe',
        targetType: 'partner_settlement',
        targetId: settlementRef.id,
        details: {
          'partenaireId': partenaireId,
          'commandeCount': commandeIds.length,
          'netAmount': netAmount,
          'periodFilter': periodFilter,
        },
        timestamp: now,
      ).toFirestore(),
    );

    await batch.commit();
    return settlementRef.id;
  }
}
