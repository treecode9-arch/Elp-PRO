import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../models/user.dart';
import '../models/enums.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/user_service.dart';
import '../services/user_cache_service.dart';

class AppState extends ChangeNotifier {
  final AuthService _authService = AuthService();
  final NotificationService _notificationService = NotificationService();
  final UserService _userService = UserService();

  AppUser? _currentUser;
  StreamSubscription<AppUser?>? _userSubscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  bool _isLoading = false;
  String? _registeredFcmToken;

  bool _requirePasswordChange = false;
  String? _selectedPartenaireId;

  // ── Deleted product alerts (30s grace period) ──
  final Map<String, DeletedProductAlert> _deletedProductAlerts = {};
  Map<String, DeletedProductAlert> get deletedProductAlerts => _deletedProductAlerts;

  // ── Notification tap callback (set by UI layer) ──
  static void Function(RemoteMessage)? onNotificationTap;

  AppUser? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  bool get isLoggedIn => _currentUser != null;
  bool get requirePasswordChange => _requirePasswordChange;

  void setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  Future<void> initializeUser() async {
    final cacheService = UserCacheService();

    // ── Phase 1: Show UI instantly from local cache ────────────────────────
    if (await cacheService.hasCache()) {
      final cachedRole = await cacheService.getCachedUserRole();
      final cachedId = await cacheService.getCachedUserId();
      final cachedName = await cacheService.getCachedDisplayName();
      if (cachedRole != null && cachedId != null) {
        _currentUser = AppUser(
          id: cachedId,
          email: '',
          phone: '',
          displayName: cachedName ?? '',
          role: cachedRole,
          createdAt: DateTime.now(),
          createdBy: '',
        );
        _syncSelectedPartenaireFromUser(_currentUser!);
        notifyListeners(); // → dashboard shown immediately
      }
    }

    // ── Phase 2: Refresh from Firestore in the background ──────────────────
    // If no cache, show a loading state
    if (_currentUser == null) {
      _isLoading = true;
      notifyListeners();
    }

    await _cancelUserSync();

    try {
      final freshUser = await _authService.getCurrentAppUser();
      if (freshUser != null) {
        _currentUser = freshUser;
        _syncSelectedPartenaireFromUser(freshUser);
        // Start sync + notifications without blocking
        unawaited(_startUserSync(freshUser));
        unawaited(NotificationService.setActiveNotificationUser(freshUser.id));
        unawaited(_initializeNotifications());
      } else {
        // Firebase session expired — cache is stale
        _currentUser = null;
        await cacheService.clearCache();
      }
    } catch (_) {
      // Network error: keep cached user (works offline)
      if (_currentUser == null) {
        await cacheService.clearCache();
      }
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> signIn(String email, String password) async {
    setLoading(true);
    try {
      final (user, isFirstLogin) = await _authService.signIn(email, password);
      await _cancelUserSync();
      _currentUser = user;
      _requirePasswordChange = isFirstLogin;
      if (_currentUser != null) {
        _syncSelectedPartenaireFromUser(_currentUser!);
        unawaited(_startUserSync(_currentUser!));
        unawaited(NotificationService.setActiveNotificationUser(_currentUser!.id));
        if (!isFirstLogin) {
          unawaited(_initializeNotifications());
        }
      }
      setLoading(false);
      return _currentUser != null;
    } catch (e) {
      setLoading(false);
      rethrow;
    }
  }

  Future<void> signOut() async {
    final user = _currentUser;
    final token =
        _registeredFcmToken ?? await _notificationService.getCurrentToken();
    await _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = null;
    if (user != null && token != null && token.trim().isNotEmpty) {
      try {
        await _userService.removeFcmTokenForUser(user.id, user.role, token);
      } catch (_) {
        // FCM cleanup must not block logout.
      }
    }
    await NotificationService.setActiveNotificationUser(null);
    _registeredFcmToken = null;
    await _cancelUserSync();
    await UserCacheService().clearCache();
    await _authService.signOut();
    _currentUser = null;
    _requirePasswordChange = false;
    notifyListeners();
  }

  Future<void> clearPasswordChangeRequirement() async {
    _requirePasswordChange = false;
    notifyListeners();
    try {
      await _initializeNotifications();
    } catch (_) {
      // Notifications init failure should not prevent first-login completion.
    }
  }

  Future<void> _startUserSync(AppUser user) async {
    await _userSubscription?.cancel();
    _userSubscription = _userService
        .streamUserByRole(user.id, user.role)
        .listen((updatedUser) {
          if (updatedUser == null) return;

          final previousUser = _currentUser;
          final previousPartenaireId = _selectedPartenaireId;
          _currentUser = updatedUser;
          _syncSelectedPartenaireFromUser(updatedUser);

          if (!_sameVisibleUser(previousUser, updatedUser) ||
              previousPartenaireId != _selectedPartenaireId) {
            notifyListeners();
          }
        }, onError: (_) {});
  }

  bool _sameVisibleUser(AppUser? a, AppUser b) {
    if (a == null) return false;
    return a.id == b.id &&
        a.email == b.email &&
        a.phone == b.phone &&
        a.displayName == b.displayName &&
        a.role == b.role &&
        a.partenaireId == b.partenaireId &&
        _sameStringList(a.partenaireIds, b.partenaireIds) &&
        _sameStringList(a.partenaireActifIds, b.partenaireActifIds) &&
        a.isActive == b.isActive &&
        a.isAvailable == b.isAvailable &&
        _sameStringList(a.zones, b.zones) &&
        a.photoUrl == b.photoUrl &&
        a.pays == b.pays &&
        a.capaciteBloquee == b.capaciteBloquee &&
        _sameStringList(a.commandesBloquantes, b.commandesBloquantes) &&
        a.dateDeblocage == b.dateDeblocage &&
        a.nbCommandesPriseCycle == b.nbCommandesPriseCycle &&
        a.debutAttente == b.debutAttente &&
        a.dureeAttenteMinutes == b.dureeAttenteMinutes;
  }

  bool _sameStringList(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _syncSelectedPartenaireFromUser(AppUser user) {
    if (user.role == UserRole.partenaire) {
      _selectedPartenaireId = user.id;
      return;
    }
    final assigned = user.partenaireIds.isNotEmpty
        ? user.partenaireIds
        : (user.partenaireId != null && user.partenaireId!.isNotEmpty)
        ? [user.partenaireId!]
        : const <String>[];
    if (assigned.isEmpty) {
      _selectedPartenaireId = null;
      return;
    }
    // Keep current local selection if it's still valid (avoids race condition
    // where the Firestore stream fires before the write propagates).
    if (_selectedPartenaireId != null &&
        assigned.contains(_selectedPartenaireId)) {
      return;
    }
    // Otherwise, pick the last active partner from Firestore.
    final actifIds = user.partenaireActifIds;
    if (actifIds.isNotEmpty) {
      final candidate = actifIds.where(assigned.contains).lastOrNull;
      if (candidate != null) {
        _selectedPartenaireId = candidate;
        return;
      }
    }
    _selectedPartenaireId = assigned.first;
  }

  Future<void> _cancelUserSync() async {
    await _userSubscription?.cancel();
    _userSubscription = null;
  }

  Future<void> _initializeNotifications() async {
    if (_currentUser == null) return;

    final token = await _notificationService.initFCM();
    if (token == null) return;
    _registeredFcmToken = token;

    await _userService.registerFcmTokenForUser(
      _currentUser!.id,
      _currentUser!.role,
      token,
    );

    // ── Token refresh listener ──
    _tokenRefreshSubscription?.cancel();
    _tokenRefreshSubscription = _notificationService.onTokenRefresh.listen((
      newToken,
    ) async {
      if (_currentUser != null) {
        if (_registeredFcmToken != null && _registeredFcmToken != newToken) {
          await _userService.removeFcmTokenForUser(
            _currentUser!.id,
            _currentUser!.role,
            _registeredFcmToken!,
          );
        }
        _registeredFcmToken = newToken;
        await _userService.registerFcmTokenForUser(
          _currentUser!.id,
          _currentUser!.role,
          newToken,
        );
      }
    });

    // ── Wire notification tap callbacks ──
    NotificationService.onMessageOpenedApp = onNotificationTap;
    NotificationService.onLocalNotificationTap = (data) {
      // Handle produit_supprime from local notification tap
      final type = data['type'] ?? '';
      if (type == 'produit_supprime') {
        final produitId = data['produitId'] ?? '';
        final produitNom = data['produitNom'] ?? '';
        if (produitId.isNotEmpty) {
          _addDeletedProductAlert(produitId, produitNom);
        }
      }
      if (onNotificationTap == null) return;
      onNotificationTap!(RemoteMessage(data: Map<String, dynamic>.from(data)));
    };
    NotificationService.onForegroundMessage = (message) {
      // Handle produit_supprime notifications
      final type = message.data['type'] ?? '';
      if (type == 'produit_supprime') {
        final produitId = message.data['produitId'] ?? '';
        final produitNom = message.data['produitNom'] ?? '';
        if (produitId.isNotEmpty) {
          _addDeletedProductAlert(produitId, produitNom);
        }
      }
    };
  }

  @override
  void dispose() {
    _tokenRefreshSubscription?.cancel();
    _userSubscription?.cancel();
    super.dispose();
  }

  // Convenience getters
  String get userId => _currentUser?.id ?? '';
  String get partenaireId {
    final user = _currentUser;
    if (user == null) return '';
    if (user.role == UserRole.partenaire) {
      return user.id;
    }
    return _selectedPartenaireId ??
        (user.partenaireActifIds.isNotEmpty
            ? user.partenaireActifIds.first
            : null) ??
        (user.partenaireIds.isNotEmpty ? user.partenaireIds.first : null) ??
        user.partenaireId ??
        '';
  }

  List<String> get partenaireIds {
    final user = _currentUser;
    if (user == null) return const [];
    if (user.role == UserRole.partenaire) return [user.id];
    if (user.partenaireIds.isNotEmpty) return user.partenaireIds;
    if (user.partenaireId != null && user.partenaireId!.isNotEmpty) {
      return [user.partenaireId!];
    }
    return const [];
  }

  Future<void> setPartenaireActif(String partenaireId) async {
    if (partenaireId.isEmpty) return;
    final user = _currentUser;
    if (user == null) return;
    if (user.role == UserRole.partenaire) return;

    final assigned = partenaireIds;
    if (!assigned.contains(partenaireId)) return;

    _selectedPartenaireId = partenaireId;
    notifyListeners();

    await _userService.setActivePartenaire(
      userId: user.id,
      role: user.role,
      partenaireId: partenaireId,
    );
  }

  UserRole? get userRole => _currentUser?.role;

  void _addDeletedProductAlert(String produitId, String produitNom) {
    _deletedProductAlerts[produitId] = DeletedProductAlert(
      produitId: produitId,
      produitNom: produitNom,
      deletedAt: DateTime.now(),
    );
    notifyListeners();

    // Auto-remove after 30 seconds
    Future.delayed(const Duration(seconds: 30), () {
      _deletedProductAlerts.remove(produitId);
      notifyListeners();
    });
  }

  void clearDeletedProductAlert(String produitId) {
    _deletedProductAlerts.remove(produitId);
    notifyListeners();
  }
}

class DeletedProductAlert {
  final String produitId;
  final String produitNom;
  final DateTime deletedAt;

  DeletedProductAlert({
    required this.produitId,
    required this.produitNom,
    required this.deletedAt,
  });

  int get secondsRemaining {
    final elapsed = DateTime.now().difference(deletedAt).inSeconds;
    return (30 - elapsed).clamp(0, 30);
  }

  bool get isExpired => secondsRemaining <= 0;
}
