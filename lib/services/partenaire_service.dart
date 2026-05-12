import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import '../config/app_constants.dart';
import '../firebase_options.dart';
import '../models/partenaire.dart';
import '../models/enums.dart';
import '../models/activity_log.dart';

class PartenaireService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference get _partenairesRef =>
      _firestore.collection(AppConstants.partenairesCollection);

  CollectionReference get _logRef =>
      _firestore.collection(AppConstants.activityLogCollection);

  // Create partenaire with Firebase Auth account (admin only)
  Future<String> createPartenaire(
    Partenaire partenaire,
    String password,
    String adminId,
  ) async {
    FirebaseApp? tempApp;
    try {
      tempApp = await Firebase.initializeApp(
        name: 'tempPartenaireCreation',
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final tempAuth = FirebaseAuth.instanceFor(app: tempApp);

      final credential = await tempAuth.createUserWithEmailAndPassword(
        email: partenaire.email,
        password: password,
      );

      final uid = credential.user!.uid;
      final now = DateTime.now();

      // Write partenaire data with AppUser fields for login
      final data = partenaire.toFirestore();
      data['displayName'] = partenaire.name;
      data['role'] = UserRole.partenaire.name;
      data['isLocked'] = false;
      data['failedLoginAttempts'] = 0;
      data['isAvailable'] = false;
      data['zones'] = <String>[];
      data['lastLogin'] = null;
      data['fcmToken'] = null;
      data['fcmTokens'] = <String>[];

      await _partenairesRef.doc(uid).set(data);

      await _logRef.add(
        ActivityLog(
          id: '',
          userId: adminId,
          action: 'partenaire_created',
          targetType: 'partenaire',
          targetId: uid,
          details: {'name': partenaire.name},
          timestamp: now,
        ).toFirestore(),
      );

      await tempAuth.signOut();
      return uid;
    } finally {
      if (tempApp != null) {
        await tempApp.delete();
      }
    }
  }

  // Get all partenaires
  Stream<List<Partenaire>> getAllPartenaires() {
    return _partenairesRef
        .orderBy('name')
        .snapshots()
        .map((s) => s.docs.map((d) => Partenaire.fromFirestore(d)).toList());
  }

  // Get active partenaires
  Stream<List<Partenaire>> getActivePartenaires() {
    return _partenairesRef
        .where('isActive', isEqualTo: true)
        .orderBy('name')
        .snapshots()
        .map((s) => s.docs.map((d) => Partenaire.fromFirestore(d)).toList());
  }

  // Get partenaire by ID
  Future<Partenaire?> getPartenaireById(String id) async {
    final doc = await _partenairesRef.doc(id).get();
    if (!doc.exists) return null;
    return Partenaire.fromFirestore(doc);
  }

  // Watch partenaire by ID (real-time)
  Stream<Partenaire?> watchPartenaireById(String id) {
    return _partenairesRef.doc(id).snapshots().map((doc) {
      if (!doc.exists) return null;
      return Partenaire.fromFirestore(doc);
    });
  }

  // Update partenaire
  Future<void> updatePartenaire(String id, Map<String, dynamic> data) async {
    await _partenairesRef.doc(id).update(data);
  }

  // Toggle active
  Future<void> toggleActive(String id, bool isActive, String adminId) async {
    await _partenairesRef.doc(id).update({'isActive': isActive});

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: adminId,
        action: isActive ? 'partenaire_activated' : 'partenaire_deactivated',
        targetType: 'partenaire',
        targetId: id,
        timestamp: DateTime.now(),
      ).toFirestore(),
    );
  }

  // Delete partenaire with cascade (products, stocks, assignments)
  Future<void> deletePartenaire({
    required String partenaireId,
    required String partenaireName,
    required String adminId,
  }) async {
    final now = DateTime.now();

    // 1. Soft-delete all products of this partenaire
    final produitsSnap = await _firestore
        .collection(AppConstants.produitsCollection)
        .where('partenaireId', isEqualTo: partenaireId)
        .get();
    for (final doc in produitsSnap.docs) {
      final batch = _firestore.batch();
      batch.update(doc.reference, {
        'isActive': false,
        'isDeleted': true,
        'deletedAt': Timestamp.fromDate(now),
      });

      // Mark isProduitDeleted on stock_livreurs for this product
      final slSnap = await _firestore
          .collection(AppConstants.stockLivreursCollection)
          .where('produitId', isEqualTo: doc.id)
          .get();
      for (final sl in slSnap.docs) {
        batch.update(sl.reference, {
          'isProduitDeleted': true,
          'updatedAt': Timestamp.fromDate(now),
        });
      }

      // Mark isProduitDeleted on stock_gestionnaires for this product
      final sgSnap = await _firestore
          .collection(AppConstants.stockGestionnairesCollection)
          .where('produitId', isEqualTo: doc.id)
          .get();
      for (final sg in sgSnap.docs) {
        batch.update(sg.reference, {
          'isProduitDeleted': true,
          'updatedAt': Timestamp.fromDate(now),
        });
      }

      await batch.commit();
    }

    // 2. Deactivate the partenaire
    await _partenairesRef.doc(partenaireId).update({
      'isActive': false,
      'isDeleted': true,
      'deletedAt': Timestamp.fromDate(now),
    });

    // 3. Remove partenaire from all assigned users
    for (final role in [
      UserRole.closeuse,
      UserRole.livreur,
      UserRole.gestionnaireStock,
      UserRole.secretaire,
    ]) {
      final collection = AppConstants.collectionForRole(role);
      final usersSnap = await _firestore
          .collection(collection)
          .where('partenaireIds', arrayContains: partenaireId)
          .get();
      for (final doc in usersSnap.docs) {
        await doc.reference.update({
          'partenaireIds': FieldValue.arrayRemove([partenaireId]),
          'partenaireActifIds': FieldValue.arrayRemove([partenaireId]),
        });
      }
    }

    // 4. Activity log
    await _logRef.add(
      ActivityLog(
        id: '',
        userId: adminId,
        action: 'partenaire_supprime',
        targetType: 'partenaire',
        targetId: partenaireId,
        details: {'name': partenaireName},
        timestamp: now,
      ).toFirestore(),
    );
  }
}
