
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import '../config/app_constants.dart';
import '../firebase_options.dart';
import '../models/user.dart';
import '../models/enums.dart';
import '../models/activity_log.dart';

class UserService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  CollectionReference _collectionFor(UserRole role) =>
      _firestore.collection(AppConstants.collectionForRole(role));

  CollectionReference get _logRef =>
      _firestore.collection(AppConstants.activityLogCollection);

  // Create a new user (admin only)
  Future<String> createUser({
    required String email,
    required String password,
    required String displayName,
    required String phone,
    required UserRole role,
    String? partenaireId,
    List<String> partenaireIds = const [],
    List<String> zones = const [],
    required String createdBy,
    String? photoUrl,
    String? pays,
  }) async {
    FirebaseApp? tempApp;
    try {
      tempApp = await Firebase.initializeApp(
        name: 'tempUserCreation',
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final tempAuth = FirebaseAuth.instanceFor(app: tempApp);

      final credential = await tempAuth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final userId = credential.user!.uid;
      final now = DateTime.now();

      final resolvedIds = partenaireIds.isNotEmpty
          ? partenaireIds
          : (partenaireId != null ? [partenaireId] : <String>[]);
      final hasPartenaire = resolvedIds.isNotEmpty;

      final user = AppUser(
        id: userId,
        email: email,
        phone: phone,
        displayName: displayName,
        role: role,
        partenaireId: resolvedIds.isNotEmpty ? resolvedIds.first : partenaireId,
        partenaireIds: resolvedIds,
        partenaireActifIds: resolvedIds,
        isActive: true,
        isAvailable: false,
        zones: zones,
        assignedAt: hasPartenaire ? now : null,
        assignedBy: hasPartenaire ? createdBy : null,
        createdAt: now,
        createdBy: createdBy,
        photoUrl: photoUrl,
        pays: pays,
      );

      // Write to the role-specific collection
      await _collectionFor(role).doc(userId).set(user.toFirestore());

      await _logRef.add(
        ActivityLog(
          id: '',
          userId: createdBy,
          action: 'user_created',
          targetType: 'user',
          targetId: userId,
          details: {
            'displayName': displayName,
            'role': role.name,
            'partenaireId': partenaireId,
            'partenaireIds': resolvedIds,
          },
          timestamp: now,
        ).toFirestore(),
      );

      await tempAuth.signOut();
      return userId;
    } finally {
      if (tempApp != null) {
        await tempApp.delete();
      }
    }
  }

  // Get user by ID — searches across all role collections
  Future<AppUser?> getUserById(String userId) async {
    for (final col in AppConstants.roleCollections) {
      final doc = await _firestore.collection(col).doc(userId).get();
      if (doc.exists) return AppUser.fromFirestore(doc);
    }
    return null;
  }

  Stream<AppUser?> streamUserByRole(String userId, UserRole role) {
    return _collectionFor(role).doc(userId).snapshots().map((doc) {
      if (!doc.exists) return null;
      return AppUser.fromFirestore(doc);
    });
  }

  // Get all admin user IDs
  Future<List<String>> getAdminUserIds() async {
    final snapshot = await _collectionFor(UserRole.admin).get();
    return snapshot.docs.map((d) => d.id).toList();
  }

  // Get all non-admin users (admin dashboard)
  Stream<List<AppUser>> getAllUsers() {
    // Merge all non-admin role collections for the admin users list.
    final closeuses = _collectionFor(UserRole.closeuse)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
    final livreurs = _collectionFor(UserRole.livreur)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
    final partenaires = _collectionFor(UserRole.partenaire)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs
            .where((d) => (d.data() as Map<String, dynamic>?)?['isDeleted'] != true)
            .map((d) => AppUser.fromFirestore(d))
            .toList());
    final gestionnairesStock = _collectionFor(UserRole.gestionnaireStock)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
    final secretaires = _collectionFor(UserRole.secretaire)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());

    return closeuses.asyncExpand((cList) {
      return livreurs.asyncExpand((lList) {
        return partenaires.asyncExpand((pList) {
          return gestionnairesStock.asyncExpand((gList) {
            return secretaires.map((sList) {
              final all = [...cList, ...lList, ...pList, ...gList, ...sList];
              all.sort((a, b) => b.createdAt.compareTo(a.createdAt));
              return all;
            });
          });
        });
      });
    });
  }

  // Get users by role
  Stream<List<AppUser>> getUsersByRole(UserRole role) {
    return _collectionFor(role)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
  }

  // Get user IDs by role (one-time query)
  Future<List<String>> getUserIdsByRole(
    UserRole role, {
    bool onlyActive = true,
  }) async {
    Query query = _collectionFor(role);
    if (onlyActive) {
      query = query.where('isActive', isEqualTo: true);
    }
    final snapshot = await query.get();
    return snapshot.docs.map((d) => d.id).toList();
  }

  // Get user IDs associated with a partenaire (partenaire role users)
  Future<List<String>> getUserIdsByPartenaire(String partenaireId) async {
    if (partenaireId.isEmpty) return const [];
    final legacy = await _collectionFor(UserRole.partenaire)
        .where('partenaireId', isEqualTo: partenaireId)
        .where('isActive', isEqualTo: true)
        .get();
    final multi = await _collectionFor(UserRole.partenaire)
        .where('partenaireIds', arrayContains: partenaireId)
        .where('isActive', isEqualTo: true)
        .get();
    final ids = <String>{
      ...legacy.docs.map((d) => d.id),
      ...multi.docs.map((d) => d.id),
    };
    return ids.toList();
  }

  // Get users by partenaire (closeuses + livreurs assigned to a partenaire)
  Stream<List<AppUser>> getUsersByPartenaire(String partenaireId) {
    if (partenaireId.isEmpty) return Stream.value([]);
    final closeusesLegacy = _collectionFor(UserRole.closeuse)
        .where('partenaireId', isEqualTo: partenaireId)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
    final closeusesMulti = _collectionFor(UserRole.closeuse)
        .where('partenaireIds', arrayContains: partenaireId)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
    final livreursLegacy = _collectionFor(UserRole.livreur)
        .where('partenaireId', isEqualTo: partenaireId)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
    final livreursMulti = _collectionFor(UserRole.livreur)
        .where('partenaireIds', arrayContains: partenaireId)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());

    return closeusesLegacy.asyncExpand((cLegacy) {
      return closeusesMulti.asyncExpand((cMulti) {
        return livreursLegacy.asyncExpand((lLegacy) {
          return livreursMulti.map((lMulti) {
            final byId = <String, AppUser>{};
            for (final u in [...cLegacy, ...cMulti, ...lLegacy, ...lMulti]) {
              byId[u.id] = u;
            }
            final all = byId.values.toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
            return all;
          });
        });
      });
    });
  }

  // Get closeuses by partenaire
  Stream<List<AppUser>> getClouseusesByPartenaire(String partenaireId) {
    if (partenaireId.isEmpty) return Stream.value([]);
    debugPrint(
      '[UserService] getClouseusesByPartenaire: partenaireId=$partenaireId',
    );
    final legacy = _collectionFor(UserRole.closeuse)
        .where('partenaireId', isEqualTo: partenaireId)
        .snapshots()
        .map((s) {
          return s.docs.map((d) => AppUser.fromFirestore(d)).toList();
        });
    final multi = _collectionFor(UserRole.closeuse)
        .where('partenaireIds', arrayContains: partenaireId)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
    return legacy.asyncExpand((legacyList) {
      return multi.map((multiList) {
        final map = <String, AppUser>{};
        for (final u in [...legacyList, ...multiList]) {
          map[u.id] = u;
        }
        return map.values.toList();
      });
    });
  }

  // Get livreurs by partenaire
  Stream<List<AppUser>> getLivreursByPartenaire(String partenaireId) {
    if (partenaireId.isEmpty) return Stream.value([]);
    debugPrint(
      '[UserService] getLivreursByPartenaire: partenaireId=$partenaireId',
    );
    final legacy = _collectionFor(UserRole.livreur)
        .where('partenaireId', isEqualTo: partenaireId)
        .snapshots()
        .map((s) {
          return s.docs.map((d) => AppUser.fromFirestore(d)).toList();
        });
    final multi = _collectionFor(UserRole.livreur)
        .where('partenaireIds', arrayContains: partenaireId)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
    return legacy.asyncExpand((legacyList) {
      return multi.map((multiList) {
        final map = <String, AppUser>{};
        for (final u in [...legacyList, ...multiList]) {
          map[u.id] = u;
        }
        return map.values.toList();
      });
    });
  }

  // Get available livreurs by zone
  Stream<List<AppUser>> getAvailableLivreursByZone(String zoneId) {
    return _collectionFor(UserRole.livreur)
        .where('isAvailable', isEqualTo: true)
        .where('isActive', isEqualTo: true)
        .where('zones', arrayContains: zoneId)
        .snapshots()
        .map((s) => s.docs.map((d) => AppUser.fromFirestore(d)).toList());
  }

  // Get available livreur IDs by zone (one-time query)
  Future<List<String>> getAvailableLivreurIdsByZone(
    String zoneId, {
    String? partenaireId,
  }) async {
    final snapshot = await _collectionFor(UserRole.livreur)
        .where('isAvailable', isEqualTo: true)
        .where('isActive', isEqualTo: true)
        .where('zones', arrayContains: zoneId)
        .get();
    return snapshot.docs
        .where((doc) {
          if (partenaireId == null || partenaireId.isEmpty) return true;
          final user = AppUser.fromFirestore(doc);
          return user.partenaireIds.contains(partenaireId) ||
              user.partenaireId == partenaireId;
        })
        .map((d) => d.id)
        .toList();
  }

  // Get gestionnaire stock IDs by partenaire (legacy + multi-assign support)
  Future<List<String>> getGestionnaireStockIdsByPartenaire(
    String partenaireId,
  ) async {
    if (partenaireId.isEmpty) return const [];

    final legacy = await _collectionFor(UserRole.gestionnaireStock)
        .where('partenaireId', isEqualTo: partenaireId)
        .where('isActive', isEqualTo: true)
        .get();
    final multi = await _collectionFor(UserRole.gestionnaireStock)
        .where('partenaireIds', arrayContains: partenaireId)
        .where('isActive', isEqualTo: true)
        .get();

    final ids = <String>{
      ...legacy.docs.map((d) => d.id),
      ...multi.docs.map((d) => d.id),
    };
    return ids.toList();
  }

  // Assign user to partenaire (admin only)
  Future<void> assignToPartenaire({
    required String userId,
    required String partenaireId,
    required UserRole role,
    required String adminId,
  }) async {
    final now = DateTime.now();
    await _collectionFor(role).doc(userId).update({
      'partenaireId': partenaireId,
      'partenaireIds': FieldValue.arrayUnion([partenaireId]),
      'partenaireActifIds': FieldValue.arrayUnion([partenaireId]),
      'partenaireActifId': partenaireId,
      'assignedAt': Timestamp.fromDate(now),
      'assignedBy': adminId,
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: adminId,
        action: 'user_assigned',
        targetType: 'user',
        targetId: userId,
        details: {'partenaireId': partenaireId},
        timestamp: now,
      ).toFirestore(),
    );
  }

  Future<void> setPartenaireAssignments({
    required String userId,
    required UserRole role,
    required List<String> partenaireIds,
    required List<String> partenaireActifIds,
    required String adminId,
  }) async {
    final now = DateTime.now();
    final normalizedIds = partenaireIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();

    // Resolve active IDs: only keep those present in normalizedIds
    final resolvedActifIds = partenaireActifIds
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && normalizedIds.contains(e))
        .toList();

    // Legacy single active ID for backward compat
    final resolvedActiveId = resolvedActifIds.isNotEmpty
        ? resolvedActifIds.first
        : null;

    final ref = _collectionFor(role).doc(userId);
    final doc = await ref.get();
    final data = (doc.data() as Map<String, dynamic>?) ?? {};
    final legacyPartenaireId = data['partenaireId'] as String?;
    final currentRawIds = data['partenaireIds'];
    final currentIds = <String>{
      if (legacyPartenaireId != null && legacyPartenaireId.trim().isNotEmpty)
        legacyPartenaireId.trim(),
      if (currentRawIds is List)
        ...currentRawIds
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty),
    };
    final nextIds = normalizedIds.toSet();
    final addedIds = nextIds.difference(currentIds).toList()..sort();
    final removedIds = currentIds.difference(nextIds).toList()..sort();

    await ref.update({
      'partenaireIds': normalizedIds,
      'partenaireActifIds': resolvedActifIds,
      'partenaireActifId': resolvedActiveId,
      'partenaireId': resolvedActiveId,
      'assignedAt': Timestamp.fromDate(now),
      'assignedBy': adminId,
    });

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: adminId,
        action: 'user_assignments_updated',
        targetType: 'user',
        targetId: userId,
        details: {
          'partenaireIds': normalizedIds,
          'partenaireActifIds': resolvedActifIds,
          'addedPartenaireIds': addedIds,
          'removedPartenaireIds': removedIds,
        },
        timestamp: now,
      ).toFirestore(),
    );
  }

  Future<void> setActivePartenaire({
    required String userId,
    required UserRole role,
    required String partenaireId,
  }) async {
    await _collectionFor(role).doc(userId).update({
      'partenaireActifId': partenaireId,
      'partenaireActifIds': [partenaireId],
    });
  }

  Future<void> setPartenaireActifIds({
    required String userId,
    required UserRole role,
    required List<String> actifIds,
  }) async {
    await _collectionFor(role).doc(userId).update({
      'partenaireActifIds': actifIds,
      'partenaireActifId': actifIds.isNotEmpty ? actifIds.first : null,
    });
  }

  // Toggle user active status
  Future<void> toggleUserActive(
    String userId,
    bool isActive,
    UserRole role,
    String adminId,
  ) async {
    await _collectionFor(role).doc(userId).update({'isActive': isActive});

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: adminId,
        action: isActive ? 'user_activated' : 'user_blocked',
        targetType: 'user',
        targetId: userId,
        timestamp: DateTime.now(),
      ).toFirestore(),
    );
  }

  // Toggle livreur availability
  Future<void> toggleAvailability(String userId, bool isAvailable) async {
    await _collectionFor(
      UserRole.livreur,
    ).doc(userId).update({'isAvailable': isAvailable});
  }

  // Unlock user account — needs role to target correct collection
  Future<void> unlockUser(String userId, UserRole role, String adminId) async {
    await _collectionFor(
      role,
    ).doc(userId).update({'isLocked': false, 'failedLoginAttempts': 0});

    await _logRef.add(
      ActivityLog(
        id: '',
        userId: adminId,
        action: 'user_unlocked',
        targetType: 'user',
        targetId: userId,
        timestamp: DateTime.now(),
      ).toFirestore(),
    );
  }

  Future<void> registerFcmTokenForUser(
    String userId,
    UserRole role,
    String token,
  ) async {
    final normalizedToken = token.trim();
    if (normalizedToken.isEmpty) return;

    try {
      await _functions.httpsCallable('registerFcmToken').call({
        'token': normalizedToken,
        'userId': userId,
        'role': role.name,
      });
    } catch (e) {
      debugPrint('[FCM] registerFcmToken failed: $e');
    }
  }

  Future<void> removeFcmTokenForUser(
    String userId,
    UserRole role,
    String token,
  ) async {
    final normalizedToken = token.trim();
    if (normalizedToken.isEmpty) return;

    try {
      await _functions.httpsCallable('unregisterFcmToken').call({
        'token': normalizedToken,
        'userId': userId,
        'role': role.name,
      });
    } catch (e) {
      debugPrint('[FCM] unregisterFcmToken failed: $e');
    }
  }

  Future<void> removeFcmTokenFromAllUsers(
    String token, {
    String? exceptUserId,
    UserRole? exceptRole,
  }) async {
    final normalizedToken = token.trim();
    if (normalizedToken.isEmpty) return;

    try {
      await _functions.httpsCallable('cleanupFcmToken').call({
        'token': normalizedToken,
        'exceptUserId': exceptUserId,
        'exceptRole': exceptRole?.name,
      });
    } catch (e) {
      debugPrint('[FCM] cleanupFcmToken failed: $e');
    }
  }


  // Backward-compatible wrapper used by existing call sites.
  Future<void> updateFcmToken(
    String userId,
    UserRole role,
    String token,
  ) {
    return registerFcmTokenForUser(userId, role, token);
  }

  // Update user profile
  Future<void> updateUserProfile(
    String userId,
    UserRole role,
    Map<String, dynamic> data,
  ) async {
    await _collectionFor(role).doc(userId).update(data);
  }
}

