import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/firestore_parsers.dart';

class PartnerSettlement {

  final String id;
  final String partenaireId;
  final String partenaireName;
  final String periodFilter;
  final DateTime periodStartAt;
  final DateTime periodEndAt;
  final List<String> commandeIds;
  final int deliveredCount;
  final double totalRecettes;
  final double totalShippingFees;
  final double totalStorageFees;
  final double netAmount;
  final String proofPhotoUrl;
  final DateTime createdAt;
  final String createdBy;

  const PartnerSettlement({
    required this.id,
    required this.partenaireId,
    required this.partenaireName,
    required this.periodFilter,
    required this.periodStartAt,
    required this.periodEndAt,
    required this.commandeIds,
    required this.deliveredCount,
    required this.totalRecettes,
    required this.totalShippingFees,
    required this.totalStorageFees,
    required this.netAmount,
    required this.proofPhotoUrl,
    required this.createdAt,
    required this.createdBy,
  });

  factory PartnerSettlement.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return PartnerSettlement(
      id: doc.id,
      partenaireId: data['partenaireId'] ?? '',
      partenaireName: data['partenaireName'] ?? '',
      periodFilter: data['periodFilter'] ?? 'custom',
      periodStartAt:
          (data['periodStartAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      periodEndAt:
          (data['periodEndAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      commandeIds: List<String>.from(data['commandeIds'] ?? const []),
      deliveredCount: parseFirestoreInt(data['deliveredCount']),
      totalRecettes: parseFirestoreDouble(data['totalRecettes']),
      totalShippingFees: parseFirestoreDouble(data['totalShippingFees']),
      totalStorageFees: parseFirestoreDouble(data['totalStorageFees']),
      netAmount: parseFirestoreDouble(data['netAmount']),

      proofPhotoUrl: data['proofPhotoUrl'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdBy: data['createdBy'] ?? '',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'partenaireId': partenaireId,
      'partenaireName': partenaireName,
      'periodFilter': periodFilter,
      'periodStartAt': Timestamp.fromDate(periodStartAt),
      'periodEndAt': Timestamp.fromDate(periodEndAt),
      'commandeIds': commandeIds,
      'deliveredCount': deliveredCount,
      'totalRecettes': totalRecettes,
      'totalShippingFees': totalShippingFees,
      'totalStorageFees': totalStorageFees,
      'netAmount': netAmount,
      'proofPhotoUrl': proofPhotoUrl,
      'createdAt': Timestamp.fromDate(createdAt),
      'createdBy': createdBy,
    };
  }
}
