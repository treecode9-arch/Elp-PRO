import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_constants.dart';
import '../models/user.dart';
import '../models/enums.dart';
import 'user_cache_service.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final UserCacheService _cacheService = UserCacheService();

  User? get currentFirebaseUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Find user doc by UID across all role collections (admins, partenaires, closeuses, livreurs).
  /// Optimized: checks cache first, uses parallel queries
  Future<(DocumentSnapshot<Map<String, dynamic>>?, String)> _findUserDocByUid(
    String uid, {
    bool useCache = true,
  }) async {
    // Try cache first for faster load
    if (useCache) {
      final cachedRole = await _cacheService.getCachedUserRole();
      if (cachedRole != null) {
        final collection = _roleToCollection(cachedRole);
        if (collection != null) {
          final doc = await _firestore.collection(collection).doc(uid).get();
          if (doc.exists) {
            return (doc, collection);
          }
        }
      }
    }
    
    // Fallback: search all collections in parallel
    final futures = <Future<(DocumentSnapshot<Map<String, dynamic>>?, String)>>[];
    
    for (final collection in AppConstants.roleCollections) {
      futures.add(
        _firestore.collection(collection).doc(uid).get().then((doc) {
          if (doc.exists) return (doc, collection);
          return (null, '');
        }),
      );
    }
    
    final results = await Future.wait(futures);
    for (final result in results) {
      if (result.$1 != null && result.$1!.exists) {
        return result;
      }
    }
    
    return (null, '');
  }
  
  /// Convert UserRole to collection name
  String? _roleToCollection(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return 'admins';
      case UserRole.partenaire:
        return 'partenaires';
      case UserRole.closeuse:
        return 'closeuses';
      case UserRole.livreur:
        return 'livreurs';
      case UserRole.gestionnaireStock:
        return 'gestionnaires_stock';
      case UserRole.secretaire:
        return 'secretaires';
    }
    // ignore: dead_code
    return null;
  }

  /// Returns (AppUser?, isFirstLogin)
  Future<(AppUser?, bool)> signIn(String email, String password) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      if (credential.user == null) return (null, false);

      final uid = credential.user!.uid;
      final (doc, collection) = await _findUserDocByUid(uid);

      if (doc == null || !doc.exists) {
        await _auth.signOut();
        return (null, false);
      }

      final userData = doc.data()!;

      if (userData['isLocked'] == true) {
        await _auth.signOut();
        throw FirebaseAuthException(
          code: 'account-locked',
          message: 'Votre compte est bloqué. Contactez l\'administrateur.',
        );
      }
      if (userData['isActive'] == false) {
        await _auth.signOut();
        throw FirebaseAuthException(
          code: 'account-disabled',
          message: 'Votre compte est désactivé.',
        );
      }

      // Reset failed attempts and update last login
      final previousLastLogin = userData['lastLogin'];
      await _firestore.collection(collection).doc(uid).update({
        'failedLoginAttempts': 0,
        'lastLogin': FieldValue.serverTimestamp(),
      });

      final appUser = AppUser.fromFirestore(
        await _firestore.collection(collection).doc(uid).get(),
      );

      // Cache user data for faster subsequent loads
      await _cacheService.cacheUser(
        userId: uid,
        email: appUser.email,
        role: appUser.role,
        displayName: appUser.displayName,
      );

      // If lastLogin was null before this login, it's the first time
      return (appUser, previousLastLogin == null);
    } on FirebaseAuthException catch (_) {
      rethrow;
    }
  }

  Future<void> signOut() async {
    // Clear persisted dashboard states so next login starts fresh
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((k) => k.startsWith('state_restoration_')).toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
    await _auth.signOut();
  }

  Future<AppUser?> getCurrentAppUser() async {
    final firebaseUser = _auth.currentUser;
    if (firebaseUser == null) return null;

    final (doc, _) = await _findUserDocByUid(firebaseUser.uid, useCache: true);
    if (doc != null && doc.exists) {
      final appUser = AppUser.fromFirestore(doc);
      
      // Update cache with fresh data
      await _cacheService.cacheUser(
        userId: appUser.id,
        email: appUser.email,
        role: appUser.role,
        displayName: appUser.displayName,
      );
      
      return appUser;
    }

    return null;
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  Future<UserCredential> createAuthUser(String email, String password) async {
    return await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }
}
