import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Service for persisting and restoring app state across app lifecycle events
/// (minimize, background, terminate, reopen)
class AppStateRestorationService {
  static final AppStateRestorationService _instance = AppStateRestorationService._internal();
  factory AppStateRestorationService() => _instance;
  AppStateRestorationService._internal();

  static const String _prefix = 'state_restoration_';

  // ── Tab Index Persistence ────────────────────────────────────────────────

  Future<void> saveTabIndex(String role, int tabIndex) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('${_prefix}tab_index_$role', tabIndex);
  }

  Future<int> getTabIndex(String role, {int defaultValue = 0}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('${_prefix}tab_index_$role') ?? defaultValue;
  }

  // ── Scroll Position Persistence ──────────────────────────────────────────

  Future<void> saveScrollPosition(String key, double offset) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('${_prefix}scroll_$key', offset);
  }

  Future<double> getScrollPosition(String key, {double defaultValue = 0.0}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble('${_prefix}scroll_$key') ?? defaultValue;
  }

  // ── Filter State Persistence ─────────────────────────────────────────────

  Future<void> saveFilters(String key, Map<String, dynamic> filters) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_prefix}filters_$key', jsonEncode(filters));
  }

  Future<Map<String, dynamic>> getFilters(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString('${_prefix}filters_$key');
    if (jsonString == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(jsonString));
    } catch (e) {
      return {};
    }
  }

  // ── Search Query Persistence ─────────────────────────────────────────────

  Future<void> saveSearchQuery(String key, String query) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_prefix}search_$key', query);
  }

  Future<String> getSearchQuery(String key, {String defaultValue = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('${_prefix}search_$key') ?? defaultValue;
  }

  // ── Form Data Persistence ────────────────────────────────────────────────

  Future<void> saveFormData(String key, Map<String, dynamic> formData) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_prefix}form_$key', jsonEncode(formData));
  }

  Future<Map<String, dynamic>> getFormData(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString('${_prefix}form_$key');
    if (jsonString == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(jsonString));
    } catch (e) {
      return {};
    }
  }

  Future<void> clearFormData(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('${_prefix}form_$key');
  }

  // ── Selected Partner Persistence ─────────────────────────────────────────

  Future<void> saveSelectedPartner(String userId, String partenaireId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_prefix}partner_$userId', partenaireId);
  }

  Future<String> getSelectedPartner(String userId, {String defaultValue = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('${_prefix}partner_$userId') ?? defaultValue;
  }

  // ── Date Range Persistence ───────────────────────────────────────────────

  Future<void> saveDateRange(String key, DateTime start, DateTime end) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_prefix}daterange_$key', jsonEncode({
      'start': start.toIso8601String(),
      'end': end.toIso8601String(),
    }));
  }

  Future<Map<String, DateTime>?> getDateRange(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final jsonString = prefs.getString('${_prefix}daterange_$key');
    if (jsonString == null) return null;
    try {
      final data = jsonDecode(jsonString) as Map<String, dynamic>;
      return {
        'start': DateTime.parse(data['start']),
        'end': DateTime.parse(data['end']),
      };
    } catch (e) {
      return null;
    }
  }

  // ── Bulk State Save/Restore ──────────────────────────────────────────────

  /// Save complete dashboard state
  Future<void> saveDashboardState({
    required String role,
    required int tabIndex,
    Map<String, dynamic>? filters,
    String? searchQuery,
    String? selectedPartner,
  }) async {
    await saveTabIndex(role, tabIndex);
    
    if (filters != null) {
      await saveFilters(role, filters);
    }
    
    if (searchQuery != null) {
      await saveSearchQuery(role, searchQuery);
    }
    
    if (selectedPartner != null) {
      await saveSelectedPartner(role, selectedPartner);
    }
  }

  /// Restore complete dashboard state
  Future<Map<String, dynamic>> restoreDashboardState(String role) async {
    return {
      'tabIndex': await getTabIndex(role),
      'filters': await getFilters(role),
      'searchQuery': await getSearchQuery(role),
      'selectedPartner': await getSelectedPartner(role),
    };
  }

  // ── Deep Navigation (last viewed commande) ─────────────────────────────

  Future<void> saveLastCommandeId(String? commandeId) async {
    final prefs = await SharedPreferences.getInstance();
    if (commandeId == null) {
      await prefs.remove('${_prefix}last_commande_id');
    } else {
      await prefs.setString('${_prefix}last_commande_id', commandeId);
    }
  }

  Future<String?> getLastCommandeId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('${_prefix}last_commande_id');
  }

  // ── Cleanup ──────────────────────────────────────────────────────────────

  /// Clear all restoration data for a specific user
  Future<void> clearUserState(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((key) => 
      key.contains(userId) || 
      key.startsWith(_prefix)
    );
    for (final key in keys) {
      await prefs.remove(key);
    }
  }

  /// Clear all restoration data
  Future<void> clearAllState() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().where((key) => 
      key.startsWith(_prefix)
    );
    for (final key in keys) {
      await prefs.remove(key);
    }
  }
}
