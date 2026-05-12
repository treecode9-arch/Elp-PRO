import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../providers/commande_cache_provider.dart';
import '../../services/commande_service.dart';
import '../../services/user_service.dart';
import '../../models/commande.dart';
import '../../models/user.dart';
import '../../models/enums.dart';
import '../../utils/helpers.dart';
import '../../config/app_constants.dart';
import '../../widgets/common_widgets.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final CommandeService _commandeService = CommandeService();
  _PeriodFilter _period = _PeriodFilter.week;

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;
    return Scaffold(
      appBar: isWide ? null : AppBar(title: const Text('Statistiques')),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildDesktopHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          const Text(
            'Statistiques',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final appState = context.watch<AppState>();
    final isAdmin = appState.userRole == UserRole.admin;
    final partenaireId = appState.partenaireId;

    final cache = context.watch<CommandeCacheProvider>();
    final String cacheKey;
    if (isAdmin) {
      cache.subscribeAllCommandes();
      cacheKey = 'all';
    } else {
      cache.subscribeByPartenaire(partenaireId);
      cacheKey = CommandeCacheProvider.keyPartenaire(partenaireId);
    }

    if (!cache.isReady(cacheKey)) {
      return const LoadingWidget();
    }

    return Builder(
      builder: (context) {
        final all = cache.get(cacheKey);
        final filtered = _applyPeriod(all);

        final total = filtered.length;
        final livrees = filtered
            .where((c) => c.status == CommandeStatus.livree)
            .length;
        final echouees = filtered
            .where((c) => c.status == CommandeStatus.tentativeEchouee)
            .length;
        final refusees = filtered
            .where((c) => c.status == CommandeStatus.refusee)
            .length;
        final annulees = filtered
            .where((c) => c.status == CommandeStatus.annulee)
            .length;
        final enAttente = filtered
            .where((c) => c.status == CommandeStatus.enAttente)
            .length;
        final tauxLivraison = total > 0 ? (livrees / total * 100) : 0.0;
        final tauxEchec = total > 0 ? ((echouees + refusees) / total * 100) : 0.0;

        // CA collecté (commandes livrées)
        final caCollecte = filtered
            .where((c) => c.status == CommandeStatus.livree)
            .fold<double>(0, (sum, c) => sum + c.totalAmount);

        // Top closeuses
        final closeuseStats = <String, _AgentStat>{};
        for (final c in filtered) {
          final id = c.closeuseId;
          closeuseStats[id] ??= _AgentStat(id);
          closeuseStats[id]!.total++;
          if (c.status == CommandeStatus.livree) closeuseStats[id]!.livrees++;
        }
        final topCloseuses = closeuseStats.values.toList()
          ..sort((a, b) => b.total.compareTo(a.total));

        // Top livreurs
        final livreurStats = <String, _AgentStat>{};
        for (final c in filtered) {
          if (c.livreurId == null) continue;
          final id = c.livreurId!;
          livreurStats[id] ??= _AgentStat(id);
          livreurStats[id]!.total++;
          if (c.status == CommandeStatus.livree) livreurStats[id]!.livrees++;
        }
        final topLivreurs = livreurStats.values.toList()
          ..sort((a, b) => b.livrees.compareTo(a.livrees));

        // Commandes par zone
        final zoneStats = <String, int>{};
        for (final c in filtered) {
          zoneStats[c.zoneId] = (zoneStats[c.zoneId] ?? 0) + 1;
        }
        final topZones = zoneStats.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: SingleChildScrollView(
              padding: EdgeInsets.all(_isWide ? 32 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Sélecteur période ─────────────────────────────────
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _PeriodFilter.values.map((p) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(p.label),
                        selected: _period == p,
                        onSelected: (_) => setState(() => _period = p),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 20),

              // ── KPI Cards ─────────────────────────────────────────
              _SectionTitle('Vue globale'),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1.5,
                children: [
                  _StatCard(
                    title: 'Total commandes',
                    value: '$total',
                    icon: Icons.shopping_cart,
                    color: AppColors.primary,
                  ),
                  _StatCard(
                    title: 'Livrées',
                    value: '$livrees',
                    icon: Icons.check_circle,
                    color: AppColors.livree,
                  ),
                  _StatCard(
                    title: 'Taux de livraison',
                    value: '${tauxLivraison.toStringAsFixed(1)}%',
                    icon: Icons.trending_up,
                    color: tauxLivraison >= 70
                        ? AppColors.success
                        : AppColors.warning,
                  ),
                  _StatCard(
                    title: 'Taux d\'échec',
                    value: '${tauxEchec.toStringAsFixed(1)}%',
                    icon: Icons.trending_down,
                    color: tauxEchec > 20
                        ? AppColors.tentativeEchouee
                        : AppColors.warning,
                  ),
                  _StatCard(
                    title: 'En attente',
                    value: '$enAttente',
                    icon: Icons.pending_actions,
                    color: AppColors.enAttente,
                  ),
                  _StatCard(
                    title: 'CA collecté',
                    value: formatCurrency(caCollecte),
                    icon: Icons.account_balance_wallet,
                    color: AppColors.success,
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ── Statuts détaillés ─────────────────────────────────
              _SectionTitle('Répartition par statut'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      _StatusRow(
                        'En attente',
                        enAttente,
                        total,
                        AppColors.enAttente,
                      ),
                      _StatusRow('Livrées', livrees, total, AppColors.livree),
                      _StatusRow(
                        'Échecs',
                        echouees,
                        total,
                        AppColors.tentativeEchouee,
                      ),
                      _StatusRow(
                        'Refusées',
                        refusees,
                        total,
                        AppColors.refusee,
                      ),
                      _StatusRow(
                        'Annulées',
                        annulees,
                        total,
                        AppColors.annulee,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ── Top closeuses ─────────────────────────────────────
              _SectionTitle('Performance closeuses'),
              if (topCloseuses.isEmpty)
                const Text(
                  'Aucune donnée',
                  style: TextStyle(color: Colors.grey),
                )
              else
                _AgentLeaderboard(
                  agentIds: topCloseuses.take(5).map((s) => s.id).toList(),
                  stats: {for (final s in topCloseuses) s.id: s},
                  role: UserRole.closeuse,
                ),
              const SizedBox(height: 24),

              // ── Top livreurs ──────────────────────────────────────
              _SectionTitle('Performance livreurs'),
              if (topLivreurs.isEmpty)
                const Text(
                  'Aucune donnée',
                  style: TextStyle(color: Colors.grey),
                )
              else
                _AgentLeaderboard(
                  agentIds: topLivreurs.take(5).map((s) => s.id).toList(),
                  stats: {for (final s in topLivreurs) s.id: s},
                  role: UserRole.livreur,
                ),
              const SizedBox(height: 24),

              // ── Top zones ─────────────────────────────────────────
              if (topZones.isNotEmpty) ...[
                _SectionTitle('Zones actives'),
                Card(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: topZones.take(5).length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final z = topZones[i];
                      final pct = total > 0
                          ? (z.value / total * 100).toStringAsFixed(0)
                          : '0';
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: AppColors.primary,
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                            ),
                          ),
                        ),
                        title: Text(z.key),
                        trailing: Text(
                          '${z.value} cmd ($pct%)',
                          style: const TextStyle(fontSize: 12),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
      },
    );
  }

  List<Commande> _applyPeriod(List<Commande> all) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_period) {
      case _PeriodFilter.day:
        return all.where((c) => c.createdAt.isAfter(today)).toList();
      case _PeriodFilter.week:
        return all
            .where(
              (c) =>
                  c.createdAt.isAfter(today.subtract(const Duration(days: 7))),
            )
            .toList();
      case _PeriodFilter.month:
        return all
            .where(
              (c) =>
                  c.createdAt.year == now.year &&
                  c.createdAt.month == now.month,
            )
            .toList();
      case _PeriodFilter.all:
        return all;
    }
  }
}

// ── Modèle interne ────────────────────────────────────────────────────────────

class _AgentStat {
  final String id;
  int total = 0;
  int livrees = 0;

  _AgentStat(this.id);

  double get taux => total > 0 ? livrees / total * 100 : 0;
}

// ── Widgets internes ──────────────────────────────────────────────────────────

enum _PeriodFilter { day, week, month, all }

extension _PeriodLabel on _PeriodFilter {
  String get label {
    switch (this) {
      case _PeriodFilter.day:
        return 'Aujourd\'hui';
      case _PeriodFilter.week:
        return '7 jours';
      case _PeriodFilter.month:
        return 'Ce mois';
      case _PeriodFilter.all:
        return 'Tout';
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(color: Colors.grey[600], fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  final String label;
  final int count;
  final int total;
  final Color color;

  const _StatusRow(this.label, this.count, this.total, this.color);

  @override
  Widget build(BuildContext context) {
    final pct = total > 0 ? count / total : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 13)),
              Text(
                '$count (${(pct * 100).toStringAsFixed(0)}%)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              backgroundColor: color.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation<Color>(color),
              minHeight: 6,
            ),
          ),
        ],
      ),
    );
  }
}

class _AgentLeaderboard extends StatelessWidget {
  final List<String> agentIds;
  final Map<String, _AgentStat> stats;
  final UserRole role;

  const _AgentLeaderboard({
    required this.agentIds,
    required this.stats,
    required this.role,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: agentIds.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final id = agentIds[i];
          final stat = stats[id]!;
          return StreamBuilder<AppUser?>(
            stream: UserService().streamUserByRole(id, role),
            builder: (context, snap) {
              final name = snap.data?.displayName ?? id.substring(0, 6);
              return ListTile(
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: AppColors.primary,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
                title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${stat.total} commandes · ${stat.taux.toStringAsFixed(0)}% livrées',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: Text(
                  '${stat.livrees} ✓',
                  style: const TextStyle(
                    color: AppColors.livree,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
