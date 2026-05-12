import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/firestore_parsers.dart';

class DeliveryZone {
  final String id;
  final String name;
  final String country;
  final String currency;
  final List<GeoPoint> polygon;
  final double defaultDeliveryFee;
  final double defaultShippingFee;
  final List<String> quartiers;
  final bool isActive;
  final DateTime createdAt;
  final String createdBy;

  DeliveryZone({
    required this.id,
    required this.name,
    this.country = 'SN',
    this.currency = 'FCFA',
    this.polygon = const [],
    this.defaultDeliveryFee = 0.0,
    this.defaultShippingFee = 0.0,
    this.quartiers = const [],
    this.isActive = true,
    required this.createdAt,
    required this.createdBy,
  });

  factory DeliveryZone.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final rawPolygon = data['polygon'] as List<dynamic>? ?? [];
    return DeliveryZone(
      id: doc.id,
      name: data['name'] ?? '',
      country: data['country'] ?? 'SN',
      currency: data['currency'] ?? 'FCFA',
      polygon: rawPolygon.map((p) => p as GeoPoint).toList(),
      defaultDeliveryFee: parseFirestoreDouble(data['defaultDeliveryFee']),
      defaultShippingFee: parseFirestoreDouble(data['defaultShippingFee']),
      quartiers: List<String>.from(data['quartiers'] ?? []),
      isActive: data['isActive'] ?? true,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdBy: data['createdBy'] ?? '',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'country': country,
      'currency': currency,
      'polygon': polygon,
      'defaultDeliveryFee': defaultDeliveryFee,
      'defaultShippingFee': defaultShippingFee,
      'quartiers': quartiers,
      'isActive': isActive,
      'createdAt': Timestamp.fromDate(createdAt),
      'createdBy': createdBy,
    };
  }
}
