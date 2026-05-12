import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/firestore_parsers.dart';

class Partenaire {
  final String id;
  final String name;
  final String phone;
  final String email;
  final String address;
  final String? logoUrl;
  final String country;
  final bool isActive;
  final bool fraisStockageActif;
  final double fraisStockagePourcentage;
  final DateTime createdAt;
  final String createdBy;

  Partenaire({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    required this.address,
    this.logoUrl,
    this.country = 'SN',
    this.isActive = true,
    this.fraisStockageActif = false,
    this.fraisStockagePourcentage = 0.0,
    required this.createdAt,
    required this.createdBy,
  });

  factory Partenaire.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Partenaire(
      id: doc.id,
      name: data['name'] ?? '',
      phone: data['phone'] ?? '',
      email: data['email'] ?? '',
      address: data['address'] ?? '',
      logoUrl: data['logoUrl'],
      country: data['country'] ?? 'SN',
      isActive: data['isActive'] ?? true,
      fraisStockageActif: data['fraisStockageActif'] ?? false,
      fraisStockagePourcentage: parseFirestoreDouble(data['fraisStockagePourcentage']),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdBy: data['createdBy'] ?? '',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'phone': phone,
      'email': email,
      'address': address,
      'logoUrl': logoUrl,
      'country': country,
      'isActive': isActive,
      'fraisStockageActif': fraisStockageActif,
      'fraisStockagePourcentage': fraisStockagePourcentage,
      'createdAt': Timestamp.fromDate(createdAt),
      'createdBy': createdBy,
    };
  }

  Partenaire copyWith({
    String? name,
    String? phone,
    String? email,
    String? address,
    String? logoUrl,
    String? country,
    bool? isActive,
    bool? fraisStockageActif,
    double? fraisStockagePourcentage,
  }) {
    return Partenaire(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      address: address ?? this.address,
      logoUrl: logoUrl ?? this.logoUrl,
      country: country ?? this.country,
      isActive: isActive ?? this.isActive,
      fraisStockageActif: fraisStockageActif ?? this.fraisStockageActif,
      fraisStockagePourcentage:
          fraisStockagePourcentage ?? this.fraisStockagePourcentage,
      createdAt: createdAt,
      createdBy: createdBy,
    );
  }
}
