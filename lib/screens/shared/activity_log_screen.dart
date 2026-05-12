import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../models/activity_log.dart';
import '../../utils/helpers.dart';
import '../../config/app_constants.dart';
import '../../widgets/common_widgets.dart';

class ActivityLogScreen extends StatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  State<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends State<ActivityLogScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _actionFilter;

  static const _actionLabels = <String, String>{
    'commande_creee': 'Commande créée',
    'commande_modifiee': 'Commande modifiée',
    'statut_modifie': 'Statut modifié',
    'paiement_modifie': 'Paiement modifié',
    'user_created': 'Utilisateur créé',
    'user_blocked': 'Utilisateur bloqué',
    'user_activated': 'Utilisateur activé',
    'user_assigned': 'Assignation',
    'user_reassigned': 'Réassignation',
  };

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() {
        _searchQuery = _searchCtrl.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;
    return Scaffold(
      appBar: isWide ? null : AppBar(
        title: const Text('Journal d\'activité'),
        actions: [
          IconButton(
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.filter_list),
                if (_actionFilter != null)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            tooltip: 'Filtrer par action',
            onPressed: _showFilterSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
        children: [
          // ── Barre de recherche ──────────────────────────────────
          Padding(
            padding: EdgeInsets.fromLTRB(isWide ? 0 : 12, 12, isWide ? 0 : 12, 0),
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Rechercher (userId, action, cible…)',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),

          // ── Chip filtre actif ───────────────────────────────────
          if (_actionFilter != null)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: isWide ? 0 : 12, vertical: 6),
              child: Row(
                children: [
                  FilterChip(
                    label: Text(
                      _actionLabels[_actionFilter!] ?? _actionFilter!,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: true,
                    onSelected: (_) => setState(() => _actionFilter = null),
                    deleteIcon: const Icon(Icons.close, size: 14),
                    onDeleted: () => setState(() => _actionFilter = null),
                  ),
                ],
              ),
            ),

          // ── Liste des logs ──────────────────────────────────────
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _firestore
                  .collection(AppConstants.activityLogCollection)
                  .orderBy('timestamp', descending: true)
                  .limit(200)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const LoadingWidget();
                }
                if (snapshot.hasError) {
                  return EmptyStateWidget(
                    icon: Icons.error_outline,
                    title: 'Erreur',
                    subtitle: '${snapshot.error}',
                  );
                }

                final docs = snapshot.data?.docs ?? [];
                final logs = docs
                    .map((d) => ActivityLog.fromFirestore(d))
                    .toList();

                // Filtrage local
                final filtered = logs.where((log) {
                  if (_actionFilter != null && log.action != _actionFilter) {
                    return false;
                  }
                  if (_searchQuery.isNotEmpty) {
                    return log.action.contains(_searchQuery) ||
                        log.userId.toLowerCase().contains(_searchQuery) ||
                        log.targetId.toLowerCase().contains(_searchQuery) ||
                        log.targetType.contains(_searchQuery) ||
                        log.details.values.any(
                          (v) =>
                              v.toString().toLowerCase().contains(_searchQuery),
                        );
                  }
                  return true;
                }).toList();

                if (filtered.isEmpty) {
                  return const EmptyStateWidget(
                    icon: Icons.history_toggle_off,
                    title: 'Aucun log',
                    subtitle: 'Aucune activité trouvée pour ces critères.',
                  );
                }

                return ListView.separated(
                  padding: EdgeInsets.symmetric(
                    horizontal: isWide ? 0 : 12,
                    vertical: 8,
                  ),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final log = filtered[i];
                    return _LogTile(log: log, actionLabels: _actionLabels);
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  ),
),
        ],
      ),
    );
  }

  Widget _buildDesktopHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(32, 16, 16, 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Journal d\'activité',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
            ),
          ),
          IconButton(
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.filter_list),
                if (_actionFilter != null)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            tooltip: 'Filtrer par action',
            onPressed: _showFilterSheet,
          ),
        ],
      ),
    );
  }

  void _showFilterSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Filtrer par action',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                if (_actionFilter != null)
                  TextButton(
                    onPressed: () {
                      setState(() => _actionFilter = null);
                      Navigator.pop(ctx);
                    },
                    child: const Text('Réinitialiser'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ChoiceChip(
                  label: const Text('Toutes'),
                  selected: _actionFilter == null,
                  onSelected: (_) {
                    setState(() => _actionFilter = null);
                    Navigator.pop(ctx);
                  },
                ),
                ..._actionLabels.entries.map(
                  (e) => ChoiceChip(
                    label: Text(e.value),
                    selected: _actionFilter == e.key,
                    onSelected: (_) {
                      setState(() => _actionFilter = e.key);
                      Navigator.pop(ctx);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Tile individuel ───────────────────────────────────────────────────────────

class _LogTile extends StatelessWidget {
  final ActivityLog log;
  final Map<String, String> actionLabels;

  const _LogTile({required this.log, required this.actionLabels});

  @override
  Widget build(BuildContext context) {
    final label = actionLabels[log.action] ?? log.action;
    final color = _colorForAction(log.action);

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(_iconForAction(log.action), color: color, size: 18),
      ),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _detailsText(log),
            style: const TextStyle(fontSize: 12),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            '${log.targetType} · ${log.targetId.length > 10 ? '${log.targetId.substring(0, 10)}…' : log.targetId}',
            style: TextStyle(fontSize: 11, color: Colors.grey[500]),
          ),
        ],
      ),
      trailing: Text(
        _formatRelative(log.timestamp),
        style: TextStyle(fontSize: 11, color: Colors.grey[500]),
      ),
      isThreeLine: true,
      onTap: () => _showDetails(context),
    );
  }

  String _detailsText(ActivityLog log) {
    if (log.details.isEmpty) return 'userId: ${log.userId.substring(0, 8)}…';
    return log.details.entries
        .take(3)
        .map((e) => '${e.key}: ${e.value}')
        .join(' · ');
  }

  String _formatRelative(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
    if (diff.inDays < 7) return 'Il y a ${diff.inDays} j';
    return formatDate(dt);
  }

  Color _colorForAction(String action) {
    if (action.startsWith('commande_')) return Colors.blue;
    if (action == 'statut_modifie') return Colors.orange;
    if (action == 'paiement_modifie') return Colors.green;
    if (action.startsWith('user_')) return Colors.purple;
    return Colors.grey;
  }

  IconData _iconForAction(String action) {
    switch (action) {
      case 'commande_creee':
        return Icons.add_shopping_cart;
      case 'commande_modifiee':
        return Icons.edit;
      case 'statut_modifie':
        return Icons.swap_horiz;
      case 'paiement_modifie':
        return Icons.payment;
      case 'user_created':
        return Icons.person_add;
      case 'user_blocked':
        return Icons.block;
      case 'user_activated':
        return Icons.check_circle;
      case 'user_assigned':
      case 'user_reassigned':
        return Icons.transfer_within_a_station;
      default:
        return Icons.history;
    }
  }

  void _showDetails(BuildContext context) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              (actionLabels[log.action] ?? log.action),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _DetailRow('Date', formatDate(log.timestamp)),
            _DetailRow('UserId', log.userId),
            _DetailRow('Cible', '${log.targetType} / ${log.targetId}'),
            if (log.details.isNotEmpty) ...[
              const Divider(),
              ...log.details.entries.map(
                (e) => _DetailRow(e.key, '${e.value}'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}
