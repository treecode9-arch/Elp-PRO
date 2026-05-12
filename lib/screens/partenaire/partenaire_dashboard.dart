import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../providers/commande_cache_provider.dart';
import '../../services/commande_service.dart';
import '../../services/user_service.dart';
import '../../models/commande.dart';
import '../../models/user.dart';
import '../../models/enums.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/shimmer_loading.dart';
import '../../widgets/animated_nav_bar.dart';
import '../../widgets/app_lifecycle_mixin.dart';
import '../../config/app_constants.dart';
import '../shared/commande_detail_screen.dart';
import '../shared/finances_screen.dart';
import '../shared/stats_screen.dart';
import 'partenaire_catalogue_screen.dart';

class PartenaireDashboard extends StatefulWidget {
  const PartenaireDashboard({super.key});

  @override
  State<PartenaireDashboard> createState() => _PartenaireDashboardState();
}

class _PartenaireDashboardState extends State<PartenaireDashboard> with WidgetsBindingObserver, AppLifecycleRestorationMixin {
  final CommandeService _commandeService = CommandeService();
  final UserService _userService = UserService();
  int _currentIndex = 0;
  int _teamSegIndex = 0;

  // Recherche & filtres commandes
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  CommandeStatus? _statusFilter;
  _PPeriodFilter _periodFilter = _PPeriodFilter.all;

  // ── State Restoration Methods ─────────────────────────────────────────────

  @override
  String get restorationKey => 'partenaire';

  @override
  Future<Map<String, dynamic>> onSaveState() async {
    return {
      'tabIndex': _currentIndex,
      'searchQuery': _searchQuery,
      'teamSegIndex': _teamSegIndex,
      'statusFilter': _statusFilter?.name,
      'periodFilter': _periodFilter.name,
    };
  }

  @override
  Future<void> onRestoreState(Map<String, dynamic> state) async {
    setState(() {
      _currentIndex = state['tabIndex'] ?? 0;
      _teamSegIndex = state['teamSegIndex'] ?? 0;
      _searchQuery = state['searchQuery'] ?? '';
      _searchCtrl.text = _searchQuery;
      
      if (state['statusFilter'] != null) {
        try {
          _statusFilter = CommandeStatus.values.byName(state['statusFilter']);
        } catch (e) {
          _statusFilter = null;
        }
      }
      
      if (state['periodFilter'] != null) {
        try {
          _periodFilter = _PPeriodFilter.values.byName(state['periodFilter']);
        } catch (e) {
          _periodFilter = _PPeriodFilter.all;
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    initRestoration();
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.toLowerCase().trim());
    });
    // Subscribe to cache after first frame (context available)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureCacheSubscription();
    });
  }

  void _ensureCacheSubscription() {
    final partenaireId = context.read<AppState>().partenaireId;
    if (partenaireId.isNotEmpty) {
      context.read<CommandeCacheProvider>().subscribeByPartenaire(partenaireId);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _changeTab(int index) {
    setState(() => _currentIndex = index);
    persistState();
  }

  Widget _buildMissingPartenaireState() {
    return const EmptyStateWidget(
      icon: Icons.business_outlined,
      title: 'Profil partenaire indisponible',
      subtitle: 'Reconnectez-vous ou attendez la synchronisation du profil.',
    );
  }

  Widget _buildErrorState(Object? error) {
    return EmptyStateWidget(
      icon: Icons.error_outline,
      title: 'Erreur de chargement',
      subtitle: '$error',
    );
  }

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  static const _navItems = [
    NavItem(icon: Icons.dashboard, label: 'Dashboard'),
    NavItem(icon: Icons.list_alt, label: 'Commandes'),
    NavItem(icon: Icons.inventory_2_outlined, label: 'Catalogue'),
    NavItem(icon: Icons.people, label: 'Équipe'),
    NavItem(icon: Icons.person, label: 'Profil'),
  ];

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Row(
          children: [
            if (isWide) _buildSideRail(),
            Expanded(
              child: Column(
                children: [
                  if (!isWide) _buildMobileAppBar(),
                  if (isWide) _buildDesktopHeader(),
                  Expanded(child: _buildBody()),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: !isWide
          ? AnimatedNavBar(
              currentIndex: _currentIndex,
              onTap: (i) => _changeTab(i),
              items: _navItems,
            )
          : null,
    );
  }

  // ── Desktop sidebar rail ─────────────────────────────────────────────────

  Widget _buildSideRail() {
    return Container(
      width: 220,
      color: Colors.white,
      child: Column(
        children: [
          const SizedBox(height: 32),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.local_shipping_outlined, size: 18, color: AppColors.primary),
                ),
                const SizedBox(width: 10),
                const Text(
                  'ExpressLogistics',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.41),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          ...List.generate(_navItems.length, (i) {
            final item = _navItems[i];
            final selected = _currentIndex == i;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _changeTab(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary.withValues(alpha: 0.08) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(item.icon, size: 20, color: selected ? AppColors.primary : AppColors.tertiaryLabel),
                      const SizedBox(width: 10),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected ? AppColors.primary : AppColors.label,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.pushNamed(context, '/notifications'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: const Row(
                  children: [
                    Icon(Icons.notifications_outlined, size: 20, color: AppColors.tertiaryLabel),
                    SizedBox(width: 10),
                    Text('Notifications', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.label)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ── Mobile app bar ────────────────────────────────────────────────────────

  Widget _buildMobileAppBar() {
    return Container(
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              const Text(
                'Partenaire',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.41),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.notifications_outlined, size: 22),
                onPressed: () => Navigator.pushNamed(context, '/notifications'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Desktop header ───────────────────────────────────────────────────────

  Widget _buildDesktopHeader() {
    final titles = ['Dashboard', 'Commandes', 'Catalogue', 'Équipe', 'Profil'];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 12),
      child: Row(
        children: [
          Text(
            titles[_currentIndex],
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.41),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    switch (_currentIndex) {
      case 0:
        return _buildDashboard();
      case 1:
        return _buildCommandes();
      case 2:
        return const PartenaireCatalogueScreen();
      case 3:
        return _buildTeam();
      case 4:
      default:
        return _buildProfile();
    }
  }


  // ── Dashboard ──────────────────────────────────────────────────────────────

  Widget _buildDashboard() {
    final partenaireId = context.watch<AppState>().partenaireId;
    final isWide = _isWide;
    if (partenaireId.isEmpty) {
      return _buildMissingPartenaireState();
    }

    // Subscribe if not yet (handles partner switch)
    final cache = context.watch<CommandeCacheProvider>();
    final cacheKey = CommandeCacheProvider.keyPartenaire(partenaireId);
    cache.subscribeByPartenaire(partenaireId);

    // Show shimmer only on very first load (no data at all yet)
    if (!cache.isReady(cacheKey)) {
      return const CommandeListShimmer();
    }

    {
        final commandes = cache.get(cacheKey);
        final today = DateTime.now();
        final todayCommandes = commandes
            .where(
              (c) =>
                  c.createdAt.year == today.year &&
                  c.createdAt.month == today.month &&
                  c.createdAt.day == today.day,
            )
            .toList();

        final enCours = todayCommandes
            .where(
              (c) =>
                  c.status == CommandeStatus.enCours ||
                  c.status == CommandeStatus.enAttentePaiement ||
                  c.status == CommandeStatus.priseEnCharge,
            )
            .length;
        final livrees = todayCommandes
            .where((c) => c.status == CommandeStatus.livree)
            .length;
        final echouees = todayCommandes
            .where((c) =>
                c.status == CommandeStatus.tentativeEchouee ||
                c.status == CommandeStatus.refusee)
            .length;
        final taux = todayCommandes.isNotEmpty
            ? (livrees / todayCommandes.length * 100).toStringAsFixed(0)
            : '0';

        return ListView(
          key: const PageStorageKey('part_dashboard'),
          padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 20),
          children: [
            // ── Résumé du jour ──────────────────────────────────
            const Text(
              'Résumé du jour',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.41),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: isWide ? 4 : 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: isWide ? 1.6 : 1.35,
              children: [
                _appleStatCard(
                  title: "Total aujourd'hui",
                  value: '${todayCommandes.length}',
                  icon: Icons.shopping_cart_outlined,
                  color: AppColors.primary,
                ),
                _appleStatCard(
                  title: 'En cours',
                  value: '$enCours',
                  icon: Icons.delivery_dining_outlined,
                  color: AppColors.enCours,
                ),
                _appleStatCard(
                  title: 'Livrées',
                  value: '$livrees',
                  icon: Icons.check_circle_outline,
                  color: AppColors.livree,
                ),
                _appleStatCard(
                  title: 'Taux de livraison',
                  value: '$taux%',
                  icon: Icons.trending_up,
                  color: echouees > 0 ? AppColors.warning : AppColors.success,
                ),
              ],
            ),
            const SizedBox(height: 24),

            // ── Accès rapide ────────────────────────────────────
            _sectionLabel('ACCÈS RAPIDE'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const StatsScreen()),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.bar_chart, size: 18, color: AppColors.primary),
                          ),
                          const SizedBox(width: 10),
                          const Text('Statistiques', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: -0.2)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const FinancesScreen()),
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.account_balance_wallet, size: 18, color: AppColors.success),
                          ),
                          const SizedBox(width: 10),
                          const Text('Finances', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: -0.2)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
    }
  }

  Widget _appleStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.41),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title,
            style: const TextStyle(fontSize: 11, color: AppColors.tertiaryLabel, fontWeight: FontWeight.w500),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  // ── Commandes ──────────────────────────────────────────────────────────────

  Widget _buildCommandes() {
    final partenaireId = context.watch<AppState>().partenaireId;
    final isWide = _isWide;
    final hasFilter = _statusFilter != null || _periodFilter != _PPeriodFilter.all;

    if (partenaireId.isEmpty) {
      return _buildMissingPartenaireState();
    }

    return Column(
      children: [
        // ── Barre de recherche (outside StreamBuilder to keep focus) ───
        Padding(
          padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 12, isWide ? 32 : 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Rechercher client, téléphone…',
                      hintStyle: const TextStyle(color: AppColors.quaternaryLabel, fontSize: 14),
                      prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.quaternaryLabel),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18, color: AppColors.quaternaryLabel),
                              onPressed: () => _searchCtrl.clear(),
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      filled: true,
                      fillColor: Colors.transparent,
                    ),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Filter button
              if (isWide)
                OutlinedButton.icon(
                  onPressed: () => _showCommandeFilterSheet(),
                  icon: Icon(Icons.tune, size: 18, color: hasFilter ? AppColors.primary : AppColors.tertiaryLabel),
                  label: Text(
                    'Filtres',
                    style: TextStyle(color: hasFilter ? AppColors.primary : AppColors.tertiaryLabel),
                  ),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    side: BorderSide(color: hasFilter ? AppColors.primary : AppColors.quaternaryLabel.withValues(alpha: 0.3)),
                  ),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      IconButton(
                        icon: Icon(Icons.tune, color: hasFilter ? AppColors.primary : AppColors.tertiaryLabel),
                        onPressed: () => _showCommandeFilterSheet(),
                        tooltip: 'Filtres',
                      ),
                      if (hasFilter)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: AppColors.error,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        // ── Chips filtres actifs ────────────────────────────────────
        if (hasFilter)
          Padding(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 6, isWide ? 32 : 16, 0),
            child: Row(
              children: [
                if (_periodFilter != _PPeriodFilter.all)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_periodFilter.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: () => setState(() => _periodFilter = _PPeriodFilter.all),
                            child: const Icon(Icons.close, size: 14, color: AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_statusFilter != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_statusFilter!.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: () => setState(() => _statusFilter = null),
                          child: const Icon(Icons.close, size: 14, color: AppColors.primary),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

        // ── Liste (from cache — no spinner on rebuild) ──────────────────
        Expanded(
          child: Builder(
            builder: (context) {
              final cache = context.watch<CommandeCacheProvider>();
              final cacheKey = CommandeCacheProvider.keyPartenaire(partenaireId);
              cache.subscribeByPartenaire(partenaireId);

              if (!cache.isReady(cacheKey)) {
                return const CommandeListShimmer();
              }

              final all = cache.get(cacheKey);
              final commandes = _applyCommandeFilters(all);

              if (commandes.isEmpty) {
                return Center(
                  child: EmptyStateWidget(
                    icon: all.isEmpty ? Icons.inbox_outlined : Icons.search_off,
                    title: all.isEmpty ? 'Aucune commande' : 'Aucun résultat',
                    subtitle: all.isEmpty
                        ? 'Les commandes apparaîtront ici.'
                        : 'Modifiez vos filtres ou votre recherche',
                  ),
                );
              }

              return ListView.separated(
                key: const PageStorageKey('part_commandes'),
                padding: EdgeInsets.only(top: 8, bottom: 80, left: isWide ? 32 : 0, right: isWide ? 32 : 0),
                itemCount: commandes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final c = commandes[index];
                  return CommandeCard(
                    clientName: c.client.name,
                    clientPhone: c.client.phone,
                    product: c.produitNom,
                    productId: c.produitId,
                    productPhotoUrl: c.produitPhotoUrl,
                    address: c.client.address,
                    status: c.status,
                    paymentStatus: c.paymentStatus,
                    totalAmount: c.totalAmount,
                    createdAt: c.createdAt,
                    closeuseNom: c.closeuseNom,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CommandeDetailScreen(commande: c),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  List<Commande> _applyCommandeFilters(List<Commande> all) {
    var result = all;

    // Filtre période
    if (_periodFilter != _PPeriodFilter.all) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      result = result.where((c) {
        switch (_periodFilter) {
          case _PPeriodFilter.today:
            return c.createdAt.isAfter(today);
          case _PPeriodFilter.week:
            return c.createdAt.isAfter(today.subtract(const Duration(days: 7)));
          case _PPeriodFilter.all:
            return true;
        }
      }).toList();
    }

    // Filtre statut
    if (_statusFilter != null) {
      result = result.where((c) => c.status == _statusFilter).toList();
    }

    // Recherche texte
    if (_searchQuery.isNotEmpty) {
      result = result.where((c) {
        return c.client.name.toLowerCase().contains(_searchQuery) ||
            c.client.phone.contains(_searchQuery) ||
            (c.client.phoneSecondary?.contains(_searchQuery) ?? false) ||
            c.produitNom.toLowerCase().contains(_searchQuery);
      }).toList();
    }

    return result;
  }

  void _showCommandeFilterSheet() {
    CommandeStatus? tempStatus = _statusFilter;
    _PPeriodFilter tempPeriod = _periodFilter;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.9,
          builder: (_, scrollController) => SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Filtres',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.41),
                    ),
                    TextButton(
                      onPressed: () {
                        setSheet(() {
                          tempStatus = null;
                          tempPeriod = _PPeriodFilter.all;
                        });
                      },
                      child: const Text('Réinitialiser', style: TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Période
                const Text(
                  'PÉRIODE',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5),
                ),
                const SizedBox(height: 8),
                CupertinoSlidingSegmentedControl<_PPeriodFilter>(
                  groupValue: tempPeriod,
                  onValueChanged: (v) => setSheet(() => tempPeriod = v ?? _PPeriodFilter.all),
                  children: {
                    for (final p in _PPeriodFilter.values)
                      p: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(p.label, style: const TextStyle(fontSize: 13)),
                      ),
                  },
                ),
                const SizedBox(height: 20),

                // Statut
                const Text(
                  'STATUT',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _filterChip('Tous', tempStatus == null, () => setSheet(() => tempStatus = null)),
                    ...CommandeStatus.values.map(
                      (s) => _filterChip(s.label, tempStatus == s, () => setSheet(() => tempStatus = s)),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Appliquer
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _statusFilter = tempStatus;
                        _periodFilter = tempPeriod;
                      });
                      Navigator.pop(ctx);
                    },
                    style: ElevatedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Appliquer', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.41)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.quaternaryLabel.withValues(alpha: 0.3),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: selected ? AppColors.primary : AppColors.label,
          ),
        ),
      ),
    );
  }

  // ── Équipe ─────────────────────────────────────────────────────────────────

  Widget _buildTeam() {
    final partenaireId = context.watch<AppState>().partenaireId;
    final isWide = _isWide;
    if (partenaireId.isEmpty) {
      return _buildMissingPartenaireState();
    }

    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 12, isWide ? 32 : 16, 0),
          child: CupertinoSlidingSegmentedControl<int>(
            groupValue: _teamSegIndex,
            onValueChanged: (i) => setState(() => _teamSegIndex = i!),
            children: const {
              0: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('Closeuses'),
              ),
              1: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('Livreurs'),
              ),
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _teamSegIndex == 0
              ? _buildUserList(
                  _userService.getClouseusesByPartenaire(partenaireId),
                  'closeuse',
                )
              : _buildUserList(
                  _userService.getLivreursByPartenaire(partenaireId),
                  'livreur',
                ),
        ),
      ],
    );
  }

  Widget _buildUserList(Stream<List<AppUser>> stream, String type) {
    return StreamBuilder<List<AppUser>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const CommandeListShimmer(itemCount: 5);
        }

        if (snapshot.hasError) {
          return _buildErrorState(snapshot.error);
        }

        final users = snapshot.data ?? [];
        if (users.isEmpty) {
          return EmptyStateWidget(
            icon: Icons.people_outline,
            title: 'Aucun $type',
          );
        }

        return ListView.separated(
          key: const PageStorageKey('part_team'),
          padding: EdgeInsets.symmetric(horizontal: _isWide ? 32 : 16, vertical: 4),
          itemCount: users.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final u = users[index];
            final isLivreur = type == 'livreur';
            return Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: (u.isActive ? AppColors.primary : AppColors.quaternaryLabel).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Text(
                          u.displayName.isNotEmpty ? u.displayName[0].toUpperCase() : '?',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: u.isActive ? AppColors.primary : AppColors.quaternaryLabel,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            u.displayName,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.41),
                          ),
                          if (!isLivreur && u.phone.isNotEmpty) ...[
                            const SizedBox(height: 1),
                            Text(u.phone, style: const TextStyle(fontSize: 12, color: AppColors.tertiaryLabel)),
                          ],
                        ],
                      ),
                    ),
                    if (isLivreur)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (u.isAvailable ? AppColors.success : AppColors.quaternaryLabel).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          u.isAvailable ? 'Disponible' : 'Indisponible',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: u.isAvailable ? AppColors.success : AppColors.quaternaryLabel,
                          ),
                        ),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (u.isActive ? AppColors.success : AppColors.quaternaryLabel).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          u.isActive ? 'Actif' : 'Inactif',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: u.isActive ? AppColors.success : AppColors.quaternaryLabel,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ── Profil ─────────────────────────────────────────────────────────────────

  Widget _buildProfile() {
    final appState = context.watch<AppState>();
    final user = appState.currentUser;
    final isWide = _isWide;
    final content = ListView(
      key: const PageStorageKey('part_profile'),
      padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 20),
      children: [
        const SizedBox(height: 8),
        Center(
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.business, size: 40, color: AppColors.primary),
              ),
              const SizedBox(height: 12),
              Text(
                user?.displayName ?? 'Partenaire',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.41),
              ),
              const SizedBox(height: 2),
              Text(
                user?.email ?? '',
                style: const TextStyle(fontSize: 14, color: AppColors.tertiaryLabel),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _sectionLabel('INFORMATIONS'),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _infoRow(Icons.phone_outlined, 'Téléphone', user?.phone ?? '—'),
              const Divider(height: 0.5, thickness: 0.5, indent: 56),
              _infoRow(Icons.badge_outlined, 'Rôle', user?.role.name ?? 'partenaire'),
              const Divider(height: 0.5, thickness: 0.5, indent: 56),
              _infoRow(Icons.visibility_outlined, 'Accès', 'Lecture seule'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline, size: 18, color: AppColors.warning),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  "La gestion des utilisateurs est centralisée chez l'administrateur.",
                  style: TextStyle(fontSize: 12, color: AppColors.warning),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _sectionLabel('COMPTE'),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          clipBehavior: Clip.antiAlias,
          child: Material(
            color: Colors.transparent,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.notifications_outlined, color: AppColors.primary),
                  title: const Text('Notifications', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                  trailing: const Icon(Icons.chevron_right, color: AppColors.quaternaryLabel),
                  onTap: () => Navigator.pushNamed(context, '/notifications'),
                ),
                const Divider(height: 0.5, thickness: 0.5),
                ListTile(
                  leading: const Icon(Icons.lock_outline, color: AppColors.primary),
                  title: const Text('Changer le mot de passe', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
                  trailing: const Icon(Icons.chevron_right, color: AppColors.quaternaryLabel),
                  onTap: () => Navigator.pushNamed(context, '/change-password'),
                ),
                const Divider(height: 0.5, thickness: 0.5),
                ListTile(
                  leading: const Icon(Icons.logout, color: AppColors.error),
                  title: const Text('Déconnexion', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.error)),
                  onTap: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Déconnexion'),
                        content: const Text('Voulez-vous vous déconnecter ?'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, false),
                            child: const Text('Annuler'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Déconnexion', style: TextStyle(color: AppColors.error)),
                          ),
                        ],
                      ),
                    );
                    if (confirm != true) return;
                    await appState.signOut();
                    if (!context.mounted) return;
                    Navigator.pushReplacementNamed(context, '/login');
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
    if (isWide) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: content,
        ),
      );
    }
    return content;
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.tertiaryLabel,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.tertiaryLabel),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: AppColors.quaternaryLabel)),
                const SizedBox(height: 1),
                Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.41)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Enum période filtre ────────────────────────────────────────────────────────

enum _PPeriodFilter {
  all,
  today,
  week;

  String get label {
    switch (this) {
      case _PPeriodFilter.all:
        return 'Toutes';
      case _PPeriodFilter.today:
        return "Aujourd'hui";
      case _PPeriodFilter.week:
        return '7 derniers jours';
    }
  }
}
