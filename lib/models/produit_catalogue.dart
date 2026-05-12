import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/firestore_parsers.dart';

class ProduitCatalogue {

  final String id;
  final String partenaireId;
  final String nom;
  final String? description;
  final String? photoUrl;
  final double prix;
  final int stockDisponible;
  final int stockEndommage;
  final int stockQuarantaine;
  final int seuilAlerte;
  final bool isActive;
  final bool isDeleted;
  final DateTime? deletedAt;
  final DateTime createdAt;
  final String createdBy;
  final bool pendingApproval;
  final String? rejectionReason;

  ProduitCatalogue({
    required this.id,
    required this.partenaireId,
    required this.nom,
    this.description,
    this.photoUrl,
    required this.prix,
    this.stockDisponible = 0,
    this.stockEndommage = 0,
    this.stockQuarantaine = 0,
    this.seuilAlerte = 5,
    this.isActive = true,
    this.isDeleted = false,
    this.deletedAt,
    required this.createdAt,
    required this.createdBy,
    this.pendingApproval = false,
    this.rejectionReason,
  });

  bool get estEnRuptureAlerte => stockDisponible <= seuilAlerte;

  factory ProduitCatalogue.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return ProduitCatalogue(
      id: doc.id,
      partenaireId: data['partenaireId'] ?? '',
      nom: data['nom'] ?? '',
      description: data['description'],
      photoUrl: data['photoUrl'],
      prix: parseFirestoreDouble(data['prix']),
      stockDisponible: parseFirestoreInt(data['stockDisponible']),
      stockEndommage: parseFirestoreInt(data['stockEndommage']),
      stockQuarantaine: parseFirestoreInt(data['stockQuarantaine']),
      seuilAlerte: parseFirestoreInt(data['seuilAlerte'], fallback: 5),

      isActive: data['isActive'] ?? true,
      isDeleted: data['isDeleted'] ?? false,
      deletedAt: (data['deletedAt'] as Timestamp?)?.toDate(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdBy: data['createdBy'] ?? '',
      pendingApproval: data['pendingApproval'] ?? false,
      rejectionReason: data['rejectionReason'],
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'partenaireId': partenaireId,
      'nom': nom,
      'description': description,
      'photoUrl': photoUrl,
      'prix': prix,
      'stockDisponible': stockDisponible,
      'stockEndommage': stockEndommage,
      'stockQuarantaine': stockQuarantaine,
      'seuilAlerte': seuilAlerte,
      'isActive': isActive,
      'isDeleted': isDeleted,
      'deletedAt': deletedAt != null ? Timestamp.fromDate(deletedAt!) : null,
      'createdAt': Timestamp.fromDate(createdAt),
      'createdBy': createdBy,
      'pendingApproval': pendingApproval,
      'rejectionReason': rejectionReason,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProduitCatalogue && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  ProduitCatalogue copyWith({
    String? nom,
    String? description,
    String? photoUrl,
    double? prix,
    int? stockDisponible,
    int? stockEndommage,
    int? stockQuarantaine,
    int? seuilAlerte,
    bool? isActive,
    bool? isDeleted,
    DateTime? deletedAt,
    bool? pendingApproval,
    String? rejectionReason,
  }) {
    return ProduitCatalogue(
      id: id,
      partenaireId: partenaireId,
      nom: nom ?? this.nom,
      description: description ?? this.description,
      photoUrl: photoUrl ?? this.photoUrl,
      prix: prix ?? this.prix,
      stockDisponible: stockDisponible ?? this.stockDisponible,
      stockEndommage: stockEndommage ?? this.stockEndommage,
      stockQuarantaine: stockQuarantaine ?? this.stockQuarantaine,
      seuilAlerte: seuilAlerte ?? this.seuilAlerte,
      isActive: isActive ?? this.isActive,
      isDeleted: isDeleted ?? this.isDeleted,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt,
      createdBy: createdBy,
      pendingApproval: pendingApproval ?? this.pendingApproval,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }
}
