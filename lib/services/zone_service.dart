import 'package:cloud_firestore/cloud_firestore.dart';
import '../config/app_constants.dart';
import '../models/zone.dart';

class ZoneService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference get _zonesRef =>
      _firestore.collection(AppConstants.zonesCollection);

  Future<String> createZone(DeliveryZone zone) async {
    final docRef = await _zonesRef.add(zone.toFirestore());
    return docRef.id;
  }

  Stream<List<DeliveryZone>> getAllZones() {
    return _zonesRef
        .where('isActive', isEqualTo: true)
        .orderBy('name')
        .snapshots()
        .map((s) => s.docs.map((d) => DeliveryZone.fromFirestore(d)).toList());
  }

  Stream<List<DeliveryZone>> getZonesByCountry(String country) {
    return _zonesRef
        .where('isActive', isEqualTo: true)
        .orderBy('name')
        .snapshots()
        .map((s) => s.docs
            .map((d) => DeliveryZone.fromFirestore(d))
            .where((z) => z.country == country)
            .toList());
  }

  Future<DeliveryZone?> getZoneById(String id) async {
    final doc = await _zonesRef.doc(id).get();
    if (!doc.exists) return null;
    return DeliveryZone.fromFirestore(doc);
  }

  Future<void> updateZone(String id, Map<String, dynamic> data) async {
    await _zonesRef.doc(id).update(data);
  }

  Future<void> deleteZone(String id) async {
    await _zonesRef.doc(id).update({'isActive': false});
  }
}
