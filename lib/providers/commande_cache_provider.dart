import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/commande.dart';
import '../models/enums.dart';
import '../services/commande_service.dart';

/// WhatsApp-style in-memory cache for commandes.
///
/// Instead of each screen owning its own StreamBuilder (which shows a spinner
/// every time it rebuilds), this provider subscribes **once** per query key and
/// keeps the latest data in memory.  Screens read data synchronously via
/// [context.watch<CommandeCacheProvider>()] — no spinner needed.
///
/// Optimistic updates: call [optimisticUpdate] to reflect an action in the UI
/// instantly (<16 ms), then fire-and-forget the server call. Firestore's
/// real-time listener will reconcile the truth within a few hundred ms.
class CommandeCacheProvider extends ChangeNotifier {
  final CommandeService _commandeService = CommandeService();

  // ── Cache storage ─────────────────────────────────────────────────────────
  final Map<String, List<Commande>> _cache = {};
  final Map<String, StreamSubscription<List<Commande>>> _subs = {};

  // Track whether at least one snapshot has arrived per key
  final Set<String> _initialized = {};

  // ── Public API ────────────────────────────────────────────────────────────

  /// True if at least one snapshot has been received for [key].
  bool isReady(String key) => _initialized.contains(key);

  /// Returns cached commandes (possibly empty list while waiting for first
  /// snapshot). Never null.
  List<Commande> get(String key) => _cache[key] ?? const [];

  // ── Subscribe helpers (call once, e.g. in initState or didChangeDependencies)

  void subscribeByPartenaire(String partenaireId, {int limit = 200}) {
    final key = keyPartenaire(partenaireId);
    _ensureSubscription(
      key,
      _commandeService.getCommandesByPartenaire(partenaireId, limit: limit),
    );
  }

  void subscribeByCloseuse(String closeuseId, {int limit = 200}) {
    final key = keyCloseuse(closeuseId);
    _ensureSubscription(
      key,
      _commandeService.getCommandesByCloseuse(closeuseId, limit: limit),
    );
  }

  void subscribeByLivreur(String livreurId, {int limit = 200}) {
    final key = keyLivreur(livreurId);
    _ensureSubscription(
      key,
      _commandeService.getCommandesByLivreur(livreurId, limit: limit),
    );
  }

  void subscribeAvailableByPartenaire(String partenaireId) {
    final key = keyAvailablePartenaire(partenaireId);
    _ensureSubscription(
      key,
      _commandeService.getAvailableCommandesByPartenaire(partenaireId),
    );
  }

  void subscribeAllCommandes() {
    const key = 'all';
    _ensureSubscription(
      key,
      _commandeService.getAllCommandes(),
    );
  }

  void subscribeAllCommandesForFinances({int limit = 500}) {
    const key = 'all_finances';
    _ensureSubscription(
      key,
      _commandeService.getAllCommandesForFinances(),
    );
  }

  // ── Key builders (deterministic, stable) ──────────────────────────────────

  static String keyPartenaire(String id) => 'partenaire_$id';
  static String keyCloseuse(String id) => 'closeuse_$id';
  static String keyLivreur(String id) => 'livreur_$id';
  static String keyAvailablePartenaire(String id) => 'avail_partenaire_$id';

  // ── Optimistic update ─────────────────────────────────────────────────────

  /// Instantly update a single commande across **all** cached lists.
  /// The Firestore listener will overwrite with the server truth shortly after.
  void optimisticUpdate(String commandeId, Commande Function(Commande) mutate) {
    bool changed = false;
    for (final key in _cache.keys) {
      final list = _cache[key]!;
      final idx = list.indexWhere((c) => c.id == commandeId);
      if (idx >= 0) {
        final updated = mutate(list[idx]);
        _cache[key] = List<Commande>.from(list)..[idx] = updated;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  /// Instantly remove a commande from a specific cache key (e.g. after take).
  void optimisticRemove(String key, String commandeId) {
    final list = _cache[key];
    if (list == null) return;
    final newList = list.where((c) => c.id != commandeId).toList();
    if (newList.length != list.length) {
      _cache[key] = newList;
      notifyListeners();
    }
  }

  /// Instantly add a commande to a specific cache key (e.g. after take → my commandes).
  void optimisticAdd(String key, Commande commande) {
    final list = _cache[key] ?? [];
    // Avoid duplicates
    if (list.any((c) => c.id == commande.id)) return;
    _cache[key] = [commande, ...list];
    notifyListeners();
  }

  // ── Cleanup ───────────────────────────────────────────────────────────────

  /// Cancel a specific subscription (e.g. on partner switch).
  void unsubscribe(String key) {
    _subs[key]?.cancel();
    _subs.remove(key);
    _cache.remove(key);
    _initialized.remove(key);
  }

  /// Cancel all subscriptions (e.g. on logout).
  void clear() {
    for (final sub in _subs.values) {
      sub.cancel();
    }
    _subs.clear();
    _cache.clear();
    _initialized.clear();
  }

  @override
  void dispose() {
    clear();
    super.dispose();
  }

  // ── Internals ─────────────────────────────────────────────────────────────

  void _ensureSubscription(String key, Stream<List<Commande>> stream) {
    if (_subs.containsKey(key)) return; // already listening
    _subs[key] = stream.listen(
      (data) {
        _cache[key] = data;
        _initialized.add(key);
        notifyListeners();
      },
      onError: (e) {
        if (kDebugMode) debugPrint('[CommandeCache] Error on $key: $e');
      },
    );
  }
}
