import 'package:shared_preferences/shared_preferences.dart';
import '../models/enums.dart';

/// Local cache for user data to avoid redundant Firestore reads on startup
class UserCacheService {
  static final UserCacheService _instance = UserCacheService._internal();
  factory UserCacheService() => _instance;
  UserCacheService._internal();

  static const String _userIdKey = 'cached_user_id';
  static const String _userEmailKey = 'cached_user_email';
  static const String _userRoleKey = 'cached_user_role';
  static const String _userNameKey = 'cached_user_name';
  static const String _cacheTimestampKey = 'cache_timestamp';
  
  /// Save user data to local cache
  Future<void> cacheUser({
    required String userId,
    required String email,
    required UserRole role,
    String? displayName,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    
    try {
      await prefs.setString(_userIdKey, userId);
      await prefs.setString(_userEmailKey, email);
      await prefs.setString(_userRoleKey, role.name);
      if (displayName != null) {
        await prefs.setString(_userNameKey, displayName);
      }
      await prefs.setInt(_cacheTimestampKey, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      // Cache failure should not break the app
    }
  }

  /// Get cached user ID (returns null if never logged in)
  Future<String?> getCachedUserId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_userIdKey);
  }

  /// Get cached user role (returns null if never logged in)
  Future<UserRole?> getCachedUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    final roleName = prefs.getString(_userRoleKey);
    if (roleName == null) return null;
    
    try {
      return UserRole.values.byName(roleName);
    } catch (e) {
      return null;
    }
  }

  /// Get cached display name
  Future<String?> getCachedDisplayName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_userNameKey);
  }

  /// Check if any cache exists (ignores age — for instant startup)
  Future<bool> hasCache() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_userIdKey) != null &&
           prefs.getString(_userRoleKey) != null;
  }

  /// Check if cache exists and is valid (within last 24h)
  Future<bool> hasValidCache() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_cacheTimestampKey);
    if (timestamp == null) return false;
    
    final now = DateTime.now().millisecondsSinceEpoch;
    return (now - timestamp) <= 24 * 60 * 60 * 1000;
  }

  /// Clear cached user data
  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userIdKey);
    await prefs.remove(_userEmailKey);
    await prefs.remove(_userRoleKey);
    await prefs.remove(_userNameKey);
    await prefs.remove(_cacheTimestampKey);
  }
}
