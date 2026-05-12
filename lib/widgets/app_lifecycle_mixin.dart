import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mixin that provides automatic state restoration when app lifecycle changes.
///
/// The hosting State must already mix-in [WidgetsBindingObserver] and call
/// `WidgetsBinding.instance.addObserver(this)` / `removeObserver(this)` in its
/// own initState / dispose (the mixin does NOT register the observer itself to
/// avoid double-registration).
///
/// Concrete classes override [restorationKey], [onSaveState] and
/// [onRestoreState].  The mixin takes care of:
///   • persisting state to SharedPreferences on background / tab switch
///   • restoring state on first build and on resume
mixin AppLifecycleRestorationMixin<T extends StatefulWidget> on State<T>, WidgetsBindingObserver {
  static const _prefix = 'state_restoration_';

  /// Unique key identifying this dashboard's persisted state.
  String get restorationKey;

  /// Return all state that should be persisted (called automatically).
  Future<Map<String, dynamic>> onSaveState();

  /// Apply previously saved state — called at init and on resume.
  Future<void> onRestoreState(Map<String, dynamic> state);

  // ── lifecycle hooks ─────────────────────────────────────────────────────

  bool _restored = false;

  /// Call once from the concrete initState (after super.initState).
  /// Restores any previously saved state.
  void initRestoration() {
    _doRestore();
  }

  Future<void> _doRestore() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_prefix$restorationKey');
    if (raw == null || raw.isEmpty) return;
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw));
      if (map.isNotEmpty && mounted) {
        await onRestoreState(map);
        _restored = true;
      }
    } catch (_) {
      // corrupted data — ignore
    }
  }

  /// Persist the current state.  Call this explicitly after meaningful state
  /// changes (tab switch, filter change, etc.) so it survives a kill.
  Future<void> persistState() async {
    final state = await onSaveState();
    if (state.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_prefix$restorationKey', jsonEncode(state));
  }

  /// Clear saved state (e.g. on logout).
  Future<void> clearPersistedState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$restorationKey');
  }

  // ── WidgetsBindingObserver ──────────────────────────────────────────────

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        persistState();
        break;
      case AppLifecycleState.resumed:
        // Only restore if this is a real resume (not the initial build)
        if (_restored) return;
        _doRestore();
        break;
    }
  }
}
