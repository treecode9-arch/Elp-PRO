import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/firestore_parsers.dart';
import 'enums.dart';


class ClientInfo {
  final String name;
  final String phone;
  final String? phoneSecondary;
  final String address;
  final String? landmark;
  final GeoPoint? location;

  ClientInfo({
    required this.name,
    required this.phone,
    this.phoneSecondary,
    required this.address,
    this.landmark,
    this.location,
  });

  factory ClientInfo.fromMap(Map<String, dynamic> data) {
    return ClientInfo(
      name: data['name'] ?? '',
      phone: data['phone'] ?? '',
      phoneSecondary: data['phoneSecondary'],
      address: data['address'] ?? '',
      landmark: data['landmark'],
      location: data['location'] as GeoPoint?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'phone': phone,
      'phoneSecondary': phoneSecondary,
      'address': address,
      'landmark': landmark,
      'location': location,
    };
  }
}

class LigneCommande {
  final String produitId;
  final String produitNom;
  final String? produitPhotoUrl;
  final int quantite;
  final double prixUnitaire;

  LigneCommande({
    required this.produitId,
    required this.produitNom,
    this.produitPhotoUrl,
    required this.quantite,
    required this.prixUnitaire,
  });

  double get sousTotal => quantite * prixUnitaire;

  factory LigneCommande.fromMap(Map<String, dynamic> data) {
    return LigneCommande(
      produitId: data['produitId'] ?? '',
      produitNom: data['produitNom'] ?? '',
      produitPhotoUrl: data['produitPhotoUrl'],
      quantite: parseFirestoreInt(data['quantite'], fallback: 1),
      prixUnitaire: parseFirestoreDouble(data['prixUnitaire']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'produitId': produitId,
      'produitNom': produitNom,
      'produitPhotoUrl': produitPhotoUrl,
      'quantite': quantite,
      'prixUnitaire': prixUnitaire,
    };
  }
}

class Commande {
  final String id;
  final String partenaireId;
  final String closeuseId;
  final String? closeuseNom;
  final String? livreurId;
  final ClientInfo client;
  final List<LigneCommande> lignes;

  // Legacy fields kept for backward compatibility with existing Firestore docs
  final String legacyProduitId;
  final String legacyProduitNom;
  final String? legacyProduitPhotoUrl;
  final int legacyQuantity;
  final double legacyPrice;

  final double deliveryFee;
  final DeliveryFeeChargedTo deliveryFeeChargedTo;
  final double shippingFee;
  final DeliveryFeeChargedTo shippingFeeChargedTo;
  final double totalAmount;
  final String zoneId;
  final CommandeStatus status;
  final FailureReason? failureReason;
  final String? failureComment;
  final int? failureQuantity;
  final DateTime? scheduledRetryDate;
  final PaymentStatus paymentStatus;
  final String? proofPhotoUrl;
  final String? platformRemittanceProofPhotoUrl;
  final String? note;
  final DateTime createdAt;
  final DateTime? takenAt;
  final DateTime? deliveredAt;
  final DateTime? fundsRemittedToPlatformAt;
  final String? fundsRemittedToPlatformBy;
  final DateTime? platformFundsConfirmedAt;
  final String? platformFundsConfirmedBy;
  final DateTime? warehouseReturnReceivedAt;
  final String? warehouseReturnReceivedBy;
  final String? warehouseReturnProofPhotoUrl;
  final WarehouseReturnDisposition? warehouseReturnDisposition;
  final String? partnerSettlementId;
  final DateTime? partnerSettlementAt;
  final String? partnerSettlementBy;
  final DateTime? cancelledAt;
  final DateTime? refusedAt;
  final DateTime updatedAt;
  final bool hasIssue;
  final String? issueReport;
  final String? issueImageUrl;
  final bool issueEscalatedToAdmin;
  final DateTime? issueReportedAt;
  final String? issueReportedBy;

  Commande({
    required this.id,
    required this.partenaireId,
    required this.closeuseId,
    this.closeuseNom,
    this.livreurId,
    required this.client,
    this.lignes = const [],
    this.legacyProduitId = '',
    this.legacyProduitNom = '',
    this.legacyProduitPhotoUrl,
    this.legacyQuantity = 1,
    this.legacyPrice = 0.0,
    required this.deliveryFee,
    this.deliveryFeeChargedTo = DeliveryFeeChargedTo.client,
    this.shippingFee = 0.0,
    this.shippingFeeChargedTo = DeliveryFeeChargedTo.client,
    required this.totalAmount,
    required this.zoneId,
    this.status = CommandeStatus.enAttente,
    this.failureReason,
    this.failureComment,
    this.failureQuantity,
    this.scheduledRetryDate,
    this.paymentStatus = PaymentStatus.nonApplicable,
    this.proofPhotoUrl,
    this.platformRemittanceProofPhotoUrl,
    this.note,
    required this.createdAt,
    this.takenAt,
    this.deliveredAt,
    this.fundsRemittedToPlatformAt,
    this.fundsRemittedToPlatformBy,
    this.platformFundsConfirmedAt,
    this.platformFundsConfirmedBy,
    this.warehouseReturnReceivedAt,
    this.warehouseReturnReceivedBy,
    this.warehouseReturnProofPhotoUrl,
    this.warehouseReturnDisposition,
    this.partnerSettlementId,
    this.partnerSettlementAt,
    this.partnerSettlementBy,
    this.cancelledAt,
    this.refusedAt,
    required this.updatedAt,
    this.hasIssue = false,
    this.issueReport,
    this.issueImageUrl,
    this.issueEscalatedToAdmin = false,
    this.issueReportedAt,
    this.issueReportedBy,
  });

  /// Compat getters — root fields are the source of truth (always updated by editCommande).
  /// For multi-product, aggregate from lignes. For single-product, prefer root fields.
  String get produitId => isMultiProduit ? lignes.first.produitId : legacyProduitId;
  String get produitNom => isMultiProduit ? lignes.first.produitNom : legacyProduitNom;
  String? get produitPhotoUrl => isMultiProduit ? lignes.first.produitPhotoUrl : legacyProduitPhotoUrl;
  int get quantity => isMultiProduit ? lignes.fold(0, (sum, l) => sum + l.quantite) : legacyQuantity;
  double get price => isMultiProduit ? lignes.fold(0.0, (sum, l) => sum + l.sousTotal) : legacyPrice;
  bool get isMultiProduit => lignes.length > 1;

  factory Commande.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;

    // Parse lignes (new multi-product format)
    final lignesData = data['lignes'] as List<dynamic>?;
    final lignes = lignesData != null && lignesData.isNotEmpty
        ? lignesData.map((l) => LigneCommande.fromMap(l as Map<String, dynamic>)).toList()
        : <LigneCommande>[];

    return Commande(
      id: doc.id,
      partenaireId: data['partenaireId'] ?? '',
      closeuseId: data['closeuseId'] ?? '',
      closeuseNom: data['closeuseNom'],
      livreurId: data['livreurId'],
      client: ClientInfo.fromMap(data['client'] ?? {}),
      lignes: lignes,
      legacyProduitId: data['produitId'] ?? '',
      legacyProduitNom: data['produitNom'] ?? '',
      legacyProduitPhotoUrl: data['produitPhotoUrl'],
      legacyQuantity: parseFirestoreInt(data['quantity'], fallback: 1),
      legacyPrice: parseFirestoreDouble(data['price']),
      deliveryFee: parseFirestoreDouble(data['deliveryFee']),

      deliveryFeeChargedTo: DeliveryFeeChargedTo.fromFirestore(
        data['deliveryFeeChargedTo'] ?? 'client',
      ),
      shippingFee: parseFirestoreDouble(data['shippingFee']),
      shippingFeeChargedTo: DeliveryFeeChargedTo.fromFirestore(
        data['shippingFeeChargedTo'] ?? 'client',
      ),
      totalAmount: parseFirestoreDouble(data['totalAmount']),

      zoneId: data['zoneId'] ?? '',
      status: CommandeStatus.fromFirestore(data['status'] ?? 'en_attente'),
      failureReason: FailureReason.fromFirestore(data['failureReason']),
      failureComment: data['failureComment'],
      failureQuantity: data['failureQuantity'] == null
          ? null
          : parseFirestoreInt(data['failureQuantity']),

      scheduledRetryDate: (data['scheduledRetryDate'] as Timestamp?)?.toDate(),
      paymentStatus: PaymentStatus.fromFirestore(
        data['paymentStatus'] ?? 'non_applicable',
      ),
      proofPhotoUrl: data['proofPhotoUrl'],
      platformRemittanceProofPhotoUrl: data['platformRemittanceProofPhotoUrl'],
      note: data['note'],
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      takenAt: (data['takenAt'] as Timestamp?)?.toDate(),
      deliveredAt: (data['deliveredAt'] as Timestamp?)?.toDate(),
      fundsRemittedToPlatformAt:
          (data['fundsRemittedToPlatformAt'] as Timestamp?)?.toDate(),
      fundsRemittedToPlatformBy: data['fundsRemittedToPlatformBy'],
      platformFundsConfirmedAt: (data['platformFundsConfirmedAt'] as Timestamp?)
          ?.toDate(),
      platformFundsConfirmedBy: data['platformFundsConfirmedBy'],
      warehouseReturnReceivedAt:
          (data['warehouseReturnReceivedAt'] as Timestamp?)?.toDate(),
      warehouseReturnReceivedBy: data['warehouseReturnReceivedBy'],
      warehouseReturnProofPhotoUrl: data['warehouseReturnProofPhotoUrl'],
      warehouseReturnDisposition: WarehouseReturnDisposition.fromFirestore(
        data['warehouseReturnDisposition'],
      ),
      partnerSettlementId: data['partnerSettlementId'],
      partnerSettlementAt: (data['partnerSettlementAt'] as Timestamp?)
          ?.toDate(),
      partnerSettlementBy: data['partnerSettlementBy'],
      cancelledAt: (data['cancelledAt'] as Timestamp?)?.toDate(),
      refusedAt: (data['refusedAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      hasIssue: data['hasIssue'] ?? false,
      issueReport: data['issueReport'],
      issueImageUrl: data['issueImageUrl'],
      issueEscalatedToAdmin: data['issueEscalatedToAdmin'] ?? false,
      issueReportedAt: (data['issueReportedAt'] as Timestamp?)?.toDate(),
      issueReportedBy: data['issueReportedBy'],
    );
  }

  Map<String, dynamic> toFirestore() {
    final map = <String, dynamic>{
      'partenaireId': partenaireId,
      'closeuseId': closeuseId,
      'closeuseNom': closeuseNom,
      'livreurId': livreurId,
      'client': client.toMap(),
      // Legacy single-product fields (kept for backward compat)
      'produitId': produitId,
      'produitNom': produitNom,
      'produitPhotoUrl': produitPhotoUrl,
      'quantity': quantity,
      'price': price,
      // Multi-product lignes
      if (lignes.isNotEmpty) 'lignes': lignes.map((l) => l.toMap()).toList(),
      'deliveryFee': deliveryFee,
      'deliveryFeeChargedTo': deliveryFeeChargedTo.firestoreValue,
      'shippingFee': shippingFee,
      'shippingFeeChargedTo': shippingFeeChargedTo.firestoreValue,
      'totalAmount': totalAmount,
      'zoneId': zoneId,
      'status': status.firestoreValue,
      'failureReason': failureReason?.firestoreValue,
      'failureComment': failureComment,
      'failureQuantity': failureQuantity,
      'scheduledRetryDate': scheduledRetryDate != null
          ? Timestamp.fromDate(scheduledRetryDate!)
          : null,
      'paymentStatus': paymentStatus.firestoreValue,
      'proofPhotoUrl': proofPhotoUrl,
      'platformRemittanceProofPhotoUrl': platformRemittanceProofPhotoUrl,
      'note': note,
      'createdAt': Timestamp.fromDate(createdAt),
      'takenAt': takenAt != null ? Timestamp.fromDate(takenAt!) : null,
      'deliveredAt': deliveredAt != null
          ? Timestamp.fromDate(deliveredAt!)
          : null,
      'fundsRemittedToPlatformAt': fundsRemittedToPlatformAt != null
          ? Timestamp.fromDate(fundsRemittedToPlatformAt!)
          : null,
      'fundsRemittedToPlatformBy': fundsRemittedToPlatformBy,
      'platformFundsConfirmedAt': platformFundsConfirmedAt != null
          ? Timestamp.fromDate(platformFundsConfirmedAt!)
          : null,
      'platformFundsConfirmedBy': platformFundsConfirmedBy,
      'warehouseReturnReceivedAt': warehouseReturnReceivedAt != null
          ? Timestamp.fromDate(warehouseReturnReceivedAt!)
          : null,
      'warehouseReturnReceivedBy': warehouseReturnReceivedBy,
      'warehouseReturnProofPhotoUrl': warehouseReturnProofPhotoUrl,
      'warehouseReturnDisposition': warehouseReturnDisposition?.firestoreValue,
      'partnerSettlementId': partnerSettlementId,
      'partnerSettlementAt': partnerSettlementAt != null
          ? Timestamp.fromDate(partnerSettlementAt!)
          : null,
      'partnerSettlementBy': partnerSettlementBy,
      'cancelledAt': cancelledAt != null
          ? Timestamp.fromDate(cancelledAt!)
          : null,
      'refusedAt': refusedAt != null
          ? Timestamp.fromDate(refusedAt!)
          : null,
      'updatedAt': Timestamp.fromDate(updatedAt),
      'hasIssue': hasIssue,
      'issueReport': issueReport,
      'issueReportedAt': issueReportedAt != null
          ? Timestamp.fromDate(issueReportedAt!)
          : null,
      'issueReportedBy': issueReportedBy,
    };
    return map;
  }

  Commande copyWith({
    String? livreurId,
    String? produitPhotoUrl,
    CommandeStatus? status,
    FailureReason? failureReason,
    String? failureComment,
    int? failureQuantity,
    DateTime? scheduledRetryDate,
    PaymentStatus? paymentStatus,
    String? proofPhotoUrl,
    String? platformRemittanceProofPhotoUrl,
    DateTime? takenAt,
    DateTime? deliveredAt,
    DateTime? fundsRemittedToPlatformAt,
    String? fundsRemittedToPlatformBy,
    DateTime? platformFundsConfirmedAt,
    String? platformFundsConfirmedBy,
    DateTime? warehouseReturnReceivedAt,
    String? warehouseReturnReceivedBy,
    String? warehouseReturnProofPhotoUrl,
    WarehouseReturnDisposition? warehouseReturnDisposition,
    String? partnerSettlementId,
    DateTime? partnerSettlementAt,
    String? partnerSettlementBy,
    DateTime? cancelledAt,
    DateTime? refusedAt,
    DateTime? updatedAt,
    bool? hasIssue,
    String? issueReport,
    DateTime? issueReportedAt,
    String? issueReportedBy,
  }) {
    return Commande(
      id: id,
      partenaireId: partenaireId,
      closeuseId: closeuseId,
      closeuseNom: closeuseNom,
      livreurId: livreurId ?? this.livreurId,
      client: client,
      lignes: lignes,
      legacyProduitId: legacyProduitId,
      legacyProduitNom: legacyProduitNom,
      legacyProduitPhotoUrl: produitPhotoUrl ?? this.legacyProduitPhotoUrl,
      legacyQuantity: legacyQuantity,
      legacyPrice: legacyPrice,
      deliveryFee: deliveryFee,
      deliveryFeeChargedTo: deliveryFeeChargedTo,
      totalAmount: totalAmount,
      zoneId: zoneId,
      status: status ?? this.status,
      failureReason: failureReason ?? this.failureReason,
      failureComment: failureComment ?? this.failureComment,
      failureQuantity: failureQuantity ?? this.failureQuantity,
      scheduledRetryDate: scheduledRetryDate ?? this.scheduledRetryDate,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      proofPhotoUrl: proofPhotoUrl ?? this.proofPhotoUrl,
      platformRemittanceProofPhotoUrl:
          platformRemittanceProofPhotoUrl ??
          this.platformRemittanceProofPhotoUrl,
      note: note,
      createdAt: createdAt,
      takenAt: takenAt ?? this.takenAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      fundsRemittedToPlatformAt:
          fundsRemittedToPlatformAt ?? this.fundsRemittedToPlatformAt,
      fundsRemittedToPlatformBy:
          fundsRemittedToPlatformBy ?? this.fundsRemittedToPlatformBy,
      platformFundsConfirmedAt:
          platformFundsConfirmedAt ?? this.platformFundsConfirmedAt,
      platformFundsConfirmedBy:
          platformFundsConfirmedBy ?? this.platformFundsConfirmedBy,
      warehouseReturnReceivedAt:
          warehouseReturnReceivedAt ?? this.warehouseReturnReceivedAt,
      warehouseReturnReceivedBy:
          warehouseReturnReceivedBy ?? this.warehouseReturnReceivedBy,
      warehouseReturnProofPhotoUrl:
          warehouseReturnProofPhotoUrl ?? this.warehouseReturnProofPhotoUrl,
      warehouseReturnDisposition:
          warehouseReturnDisposition ?? this.warehouseReturnDisposition,
      partnerSettlementId: partnerSettlementId ?? this.partnerSettlementId,
      partnerSettlementAt: partnerSettlementAt ?? this.partnerSettlementAt,
      partnerSettlementBy: partnerSettlementBy ?? this.partnerSettlementBy,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      refusedAt: refusedAt ?? this.refusedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      hasIssue: hasIssue ?? this.hasIssue,
      issueReport: issueReport ?? this.issueReport,
      issueReportedAt: issueReportedAt ?? this.issueReportedAt,
      issueReportedBy: issueReportedBy ?? this.issueReportedBy,
    );
  }
}
