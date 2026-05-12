import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../providers/commande_cache_provider.dart';
import '../../services/commande_service.dart';
import '../../services/catalogue_service.dart';
import '../../services/partenaire_service.dart';
import '../../config/app_constants.dart';
import '../../services/zone_service.dart';
import '../../models/commande.dart';
import '../../models/enums.dart';
import '../../models/produit_catalogue.dart';
import '../../models/partenaire.dart';
import '../../models/zone.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/shimmer_loading.dart';
import '../../widgets/swipeable_commande.dart';
import '../../widgets/animated_nav_bar.dart';
import '../../widgets/app_lifecycle_mixin.dart';
import '../../utils/helpers.dart';
import '../../widgets/address_autocomplete_field.dart';
import '../shared/commande_detail_screen.dart';

class CloseuseDashboard extends StatefulWidget {
  const CloseuseDashboard({super.key});

  @override
  State<CloseuseDashboard> createState() => _CloseuseDashboardState();
}

class _CloseuseDashboardState extends State<CloseuseDashboard> with WidgetsBindingObserver, AppLifecycleRestorationMixin {
  final CommandeService _commandeService = CommandeService();
  final CatalogueService _catalogueService = CatalogueService();
  final PartenaireService _partenaireService = PartenaireService();
  int _currentIndex = 0;

  // Recherche & filtres
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  CommandeStatus? _statusFilter; // null = tous
  _PeriodFilter _periodFilter = _PeriodFilter.all;

  // ── State Restoration Methods ─────────────────────────────────────────────

  @override
  String get restorationKey => 'closeuse';

  @override
  Future<Map<String, dynamic>> onSaveState() async {
    return {
      'tabIndex': _currentIndex,
      'searchQuery': _searchQuery,
      'statusFilter': _statusFilter?.name,
      'periodFilter': _periodFilter.name,
    };
  }

  @override
  Future<void> onRestoreState(Map<String, dynamic> state) async {
    setState(() {
      _currentIndex = state['tabIndex'] ?? 0;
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
          _periodFilter = _PeriodFilter.values.byName(state['periodFilter']);
        } catch (e) {
          _periodFilter = _PeriodFilter.all;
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

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  static const _navItems = [
    NavItem(icon: Icons.list_alt, label: 'Commandes'),
    NavItem(icon: Icons.person, label: 'Profil'),
  ];

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final partenaires = appState.partenaireIds;
    final partenaireActif = appState.partenaireId;
    final isWide = _isWide;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Row(
          children: [
            if (isWide) _buildSideRail(partenaires, partenaireActif, appState),
            Expanded(
              child: Column(
                children: [
                  if (!isWide) _buildMobileAppBar(partenaires, partenaireActif, appState),
                  if (isWide) _buildDesktopHeader(),
                  Expanded(child: _buildCurrentTab()),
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

  Widget _buildCurrentTab() {
    switch (_currentIndex) {
      case 0:
        return _buildCommandesList();
      case 1:
      default:
        return _buildProfile();
    }
  }

  // ── Desktop sidebar rail ─────────────────────────────────────────────────

  Widget _buildSideRail(List<String> partenaires, String partenaireActif, AppState appState) {
    return Container(
      width: 220,
      color: Colors.white,
      child: Column(
        children: [
          const SizedBox(height: 32),
          // Logo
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
          // Nav items
          ...List.generate(_navItems.length, (i) {
            final item = _navItems[i];
            final selected = _currentIndex == i;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _currentIndex = i),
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
          // Partner switcher
          StreamBuilder<List<Partenaire>>(
            stream: _partenaireService.getActivePartenaires(),
            builder: (context, snapshot) {
              final all = snapshot.data ?? const <Partenaire>[];
              final nameById = {for (final p in all) p.id: p.name};
              final activeIds = partenaires.where((id) => nameById.containsKey(id)).toList();
              if (activeIds.length <= 1) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: DropdownButton<String>(
                    value: activeIds.contains(partenaireActif) ? partenaireActif : null,
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    icon: const Icon(Icons.swap_horiz, size: 18, color: AppColors.tertiaryLabel),
                    items: activeIds
                        .map((id) => DropdownMenuItem(
                              value: id,
                              child: Text(
                                nameById[id] ?? id,
                                style: const TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (id) {
                      if (id != null) appState.setPartenaireActif(id);
                    },
                  ),
                ),
              );
            },
          ),
          // Notifications
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.pushNamed(context, '/notifications'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_outlined, size: 20, color: AppColors.tertiaryLabel),
                    const SizedBox(width: 10),
                    const Text('Notifications', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.label)),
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

  Widget _buildMobileAppBar(List<String> partenaires, String partenaireActif, AppState appState) {
    return Container(
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              const Text(
                'Closeuse',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.41),
              ),
              const Spacer(),
              if (partenaires.length > 1)
                StreamBuilder<List<Partenaire>>(
                  stream: _partenaireService.getActivePartenaires(),
                  builder: (context, snapshot) {
                    final all = snapshot.data ?? const <Partenaire>[];
                    final nameById = {for (final p in all) p.id: p.name};
                    return PopupMenuButton<String>(
                      tooltip: 'Changer de partenaire',
                      icon: const Icon(Icons.business, size: 22),
                      onSelected: (id) => appState.setPartenaireActif(id),
                      itemBuilder: (_) => partenaires
                          .map((id) => PopupMenuItem<String>(
                                value: id,
                                child: Row(
                                  children: [
                                    if (id == partenaireActif)
                                      const Padding(
                                        padding: EdgeInsets.only(right: 6),
                                        child: Icon(Icons.check, size: 16, color: AppColors.primary),
                                      ),
                                    Flexible(child: Text(nameById[id] ?? id, overflow: TextOverflow.ellipsis)),
                                  ],
                                ),
                              ))
                          .toList(),
                    );
                  },
                ),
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
    final titles = ['Commandes', 'Profil'];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 12),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Closeuse',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.tertiaryLabel),
              ),
              Text(
                titles[_currentIndex],
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.41),
              ),
            ],
          ),
          const Spacer(),
          if (_currentIndex == 0)
            ElevatedButton.icon(
              onPressed: () => _showCreateCommandeDialog(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Nouvelle commande'),
              style: ElevatedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                elevation: 0,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCommandesList() {
    final userId = context.read<AppState>().userId;
    final hasFilter =
        _statusFilter != null || _periodFilter != _PeriodFilter.all;
    final isWide = _isWide;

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
              if (!isWide) ...[
                const SizedBox(width: 4),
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
                  child: IconButton(
                    icon: const Icon(Icons.add, color: AppColors.primary),
                    onPressed: () => _showCreateCommandeDialog(),
                    tooltip: 'Nouvelle commande',
                  ),
                ),
                const SizedBox(width: 4),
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
                        onPressed: () => _showFilterSheet(),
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
              if (isWide) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _showFilterSheet(),
                  icon: Icon(Icons.tune, size: 18, color: hasFilter ? AppColors.primary : AppColors.tertiaryLabel),
                  label: Text(
                    'Filtres',
                    style: TextStyle(color: hasFilter ? AppColors.primary : AppColors.tertiaryLabel),
                  ),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    side: BorderSide(color: hasFilter ? AppColors.primary : AppColors.quaternaryLabel.withValues(alpha: 0.3)),
                  ),
                ),
              ],
            ],
          ),
        ),

        // ── Chips filtres actifs ────────────────────────────────────
        if (hasFilter)
          Padding(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 6, isWide ? 32 : 16, 0),
            child: Row(
              children: [
                if (_periodFilter != _PeriodFilter.all)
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
                            onTap: () => setState(() => _periodFilter = _PeriodFilter.all),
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
              final cacheKey = CommandeCacheProvider.keyCloseuse(userId);
              cache.subscribeByCloseuse(userId);

              if (!cache.isReady(cacheKey)) {
                return const CommandeListShimmer();
              }

              final all = cache.get(cacheKey);
              final commandes = _applyFilters(all);

              if (commandes.isEmpty) {
                return Center(
                  child: EmptyStateWidget(
                    icon: all.isEmpty
                        ? Icons.inbox_outlined
                        : Icons.search_off,
                    title: all.isEmpty
                        ? 'Aucune commande'
                        : 'Aucun résultat',
                    subtitle: all.isEmpty
                        ? 'Appuyez sur + pour créer votre première commande'
                        : 'Modifiez vos filtres ou votre recherche',
                  ),
                );
              }

              return ListView.separated(
                key: const PageStorageKey('closeuse_commandes'),
                padding: EdgeInsets.only(top: 8, bottom: 80, left: isWide ? 32 : 0, right: isWide ? 32 : 0),
                itemCount: commandes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final c = commandes[index];
                  return SwipeableCommande(
                    dismissKey: ValueKey(c.id),
                    onSwipeLeft: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => CommandeDetailScreen(commande: c),
                      ),
                    ),
                    leftLabel: 'Détails',
                    leftIcon: Icons.info_outline,
                    child: CommandeCard(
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
                      hasIssue: c.hasIssue,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CommandeDetailScreen(commande: c),
                        ),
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

  List<Commande> _applyFilters(List<Commande> all) {
    final partenaireActif = context.read<AppState>().partenaireId;
    var result = all.where((c) => c.partenaireId == partenaireActif).toList();

    // Filtre période
    if (_periodFilter != _PeriodFilter.all) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      result = result.where((c) {
        switch (_periodFilter) {
          case _PeriodFilter.today:
            return c.createdAt.isAfter(today);
          case _PeriodFilter.week:
            return c.createdAt.isAfter(today.subtract(const Duration(days: 7)));
          case _PeriodFilter.all:
            return true;
        }
      }).toList();
    }

    // Filtre statut
    if (_statusFilter != null) {
      result = result.where((c) => c.status == _statusFilter).toList();
    }

    // Recherche texte (nom ou téléphone)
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

  void _showFilterSheet() {
    CommandeStatus? tempStatus = _statusFilter;
    _PeriodFilter tempPeriod = _periodFilter;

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
                          tempPeriod = _PeriodFilter.all;
                        });
                      },
                      child: const Text('Réinitialiser', style: TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Période ───────────────────────────────────────────────
                const Text(
                  'PÉRIODE',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5),
                ),
                const SizedBox(height: 8),
                CupertinoSlidingSegmentedControl<_PeriodFilter>(
                  groupValue: tempPeriod,
                  onValueChanged: (v) => setSheet(() => tempPeriod = v ?? _PeriodFilter.all),
                  children: {
                    for (final p in _PeriodFilter.values)
                      p: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(p.label, style: const TextStyle(fontSize: 13)),
                      ),
                  },
                ),
                const SizedBox(height: 20),

                // ── Statut ────────────────────────────────────────────────
                const Text(
                  'STATUT',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _statusChip('Tous', tempStatus == null, () => setSheet(() => tempStatus = null)),
                    ...CommandeStatus.values.map(
                      (s) => _statusChip(s.label, tempStatus == s, () => setSheet(() => tempStatus = s)),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // ── Appliquer ─────────────────────────────────────────────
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

  Widget _statusChip(String label, bool selected, VoidCallback onTap) {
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

  Widget _buildProfile() {
    final appState = context.watch<AppState>();
    final user = appState.currentUser;
    final isWide = _isWide;
    final content = ListView(
      key: const PageStorageKey('closeuse_profile'),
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
                child: const Icon(Icons.person, size: 40, color: AppColors.primary),
              ),
              const SizedBox(height: 12),
              Text(
                user?.displayName ?? 'Closeuse',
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
              StreamBuilder<List<Partenaire>>(
                stream: _partenaireService.getActivePartenaires(),
                builder: (context, snap) {
                  final all = snap.data ?? const <Partenaire>[];
                  final assigned = appState.partenaireIds;
                  final names = all.where((p) => assigned.contains(p.id)).map((p) => p.name).toList();
                  return _infoRow(Icons.business_outlined, 'Partenaire(s)', names.isEmpty ? '—' : names.join(', '));
                },
              ),
              const Divider(height: 0.5, thickness: 0.5, indent: 56),
              _infoRow(Icons.badge_outlined, 'Rôle', user?.role.name ?? 'closeuse'),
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

  void _showCreateCommandeDialog() {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final phone2Ctrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final landmarkCtrl = TextEditingController();
    final deliveryFeeCtrl = TextEditingController(text: '0');
    final shippingFeeCtrl = TextEditingController(text: '0');
    final noteCtrl = TextEditingController();
    String? selectedPartenaireId;
    String partenaireCountry = 'SN';
    String? selectedZoneId;
    DeliveryFeeChargedTo? selectedDeliveryFeeChargedTo =
        DeliveryFeeChargedTo.client;
    DeliveryFeeChargedTo? selectedShippingFeeChargedTo =
        DeliveryFeeChargedTo.client;
    bool skipShippingFee = false;
    bool forceSkipShipping = false;
    bool forceApplyShipping = false;
    bool forceDeliveryToPartenaire = false;

    // Multi-product lignes
    final lignes = <_LigneDialogEntry>[];

    // Auto-détection de zone depuis l'adresse
    List<DeliveryZone> dialogZones = [];
    void Function(void Function())? dialogSetState;

    addressCtrl.addListener(() {
      if (dialogSetState == null || dialogZones.isEmpty) return;
      final detected = detectZoneFromAddress(addressCtrl.text, dialogZones);
      if (detected != null && detected.id != selectedZoneId) {
        dialogSetState!(() {
          selectedZoneId = detected.id;
          deliveryFeeCtrl.text = detected.defaultDeliveryFee.toStringAsFixed(0);
          final isLocal = _isLocalZone(detected.name);
          final isZone4 = _isZone4(detected.name);
          forceSkipShipping = isLocal;
          forceApplyShipping = isZone4;
          if (isLocal) {
            skipShippingFee = true;
            shippingFeeCtrl.text = '0';
          } else {
            if (isZone4) skipShippingFee = false;
            shippingFeeCtrl.text = skipShippingFee
                ? '0'
                : detected.defaultShippingFee.toStringAsFixed(0);
          }
          forceDeliveryToPartenaire = _isPartnerDeliveryZone(detected.name);
          if (forceDeliveryToPartenaire) {
            selectedDeliveryFeeChargedTo = DeliveryFeeChargedTo.partenaire;
          }
        });
      }
    });

    final appState = context.read<AppState>();
    final partenaires = appState.partenaireIds;
    // Default to active partner
    selectedPartenaireId = appState.partenaireId;
    final initialPartenaireId = selectedPartenaireId;
    _partenaireService.getPartenaireById(initialPartenaireId).then((p) {
      if (p == null || !mounted) return;

      if (dialogSetState == null) {
        partenaireCountry = p.country;
        return;
      }
      dialogSetState!(() {
        partenaireCountry = p.country;
        selectedZoneId = null;
        dialogZones = [];
      });
    });


    showModalBottomSheet(

      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            dialogSetState = setDialogState;
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
                left: 16,
                right: 16,
                top: 8,
              ),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Handle
                      Center(
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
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
                            'Nouvelle commande',
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.41),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 22),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // ── Section Partenaire ──────────────────────────────
                      _formSectionLabel('PARTENAIRE'),
                      const SizedBox(height: 6),
                      if (partenaires.length > 1)
                        StreamBuilder<List<Partenaire>>(
                          stream: _partenaireService.getActivePartenaires(),
                          builder: (context, snap) {
                            final all = snap.data ?? const <Partenaire>[];
                            final assigned = all.where((p) => partenaires.contains(p.id)).toList();
                            return DropdownButtonFormField<String>(
                              key: ValueKey('partner_$selectedPartenaireId'),
                              value: selectedPartenaireId,
                              isExpanded: true,
                              decoration: _formFieldDecoration(Icons.business_outlined, 'Partenaire *'),
                              items: assigned
                                  .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name)))
                                  .toList(),
                              onChanged: (v) {
                                setDialogState(() {
                                  selectedPartenaireId = v;
                                  final p = assigned.where((p) => p.id == v).firstOrNull;
                                  partenaireCountry = p?.country ?? 'SN';
                                  selectedZoneId = null;
                                  dialogZones = [];
                                  lignes.clear();
                                });
                              },
                              validator: (v) => v == null ? 'Partenaire requis' : null,
                            );
                          },
                        )
                      else
                        StreamBuilder<List<Partenaire>>(
                          stream: _partenaireService.getActivePartenaires(),
                          builder: (context, snap) {
                            final all = snap.data ?? const <Partenaire>[];
                            final match = all.where((p) => p.id == selectedPartenaireId).firstOrNull;
                            if (match != null && partenaireCountry != match.country) {
                              partenaireCountry = match.country;
                            }
                            final name = match?.name ?? '—';
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.business_outlined, size: 18, color: AppColors.tertiaryLabel),
                                  const SizedBox(width: 8),
                                  Text(name, style: const TextStyle(fontSize: 14, color: AppColors.label)),
                                ],
                              ),
                            );
                          },
                        ),
                      const SizedBox(height: 16),

                      // ── Section Client ──────────────────────────────────
                      _formSectionLabel('CLIENT'),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: nameCtrl,
                        decoration: _formFieldDecoration(Icons.person_outline, 'Nom du client *'),
                        validator: (v) => v == null || v.length < 2 ? 'Min 2 caractères' : null,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: _formFieldDecoration(Icons.phone, 'Téléphone *'),
                              validator: (v) => v == null || !isValidPhone(v) ? 'Numéro invalide' : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: phone2Ctrl,
                              keyboardType: TextInputType.phone,
                              decoration: _formFieldDecoration(Icons.phone_forwarded, 'Tél. secondaire'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      AddressAutocompleteField(
                        controller: addressCtrl,
                        labelText: 'Adresse de livraison *',
                        country: partenaireCountry.toLowerCase(),
                        validator: (v) => v == null || v.isEmpty ? 'Adresse requise' : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: landmarkCtrl,
                        decoration: _formFieldDecoration(Icons.pin_drop_outlined, 'Point de repère'),
                      ),
                      const SizedBox(height: 16),

                      // ── Section Produits (multi-lignes) ────────────────
                      _formSectionLabel('PRODUITS'),
                      const SizedBox(height: 6),
                      // Zone selector
                      StreamBuilder<List<DeliveryZone>>(
                        stream: ZoneService().getZonesByCountry(partenaireCountry),
                        builder: (context, snapshot) {
                          final zones = snapshot.data ?? [];
                          if (zones.isNotEmpty && dialogZones.length != zones.length) {
                            dialogZones = zones;
                            // Re-attempt zone detection when zones arrive and address is already filled
                            if (addressCtrl.text.length >= 3 && selectedZoneId == null) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                final detected = detectZoneFromAddress(addressCtrl.text, zones);
                                if (detected != null && detected.id != selectedZoneId) {
                                  setDialogState(() {
                                    selectedZoneId = detected.id;
                                    deliveryFeeCtrl.text = detected.defaultDeliveryFee.toStringAsFixed(0);
                                    final isLocal = _isLocalZone(detected.name);
                                    final isZone4 = _isZone4(detected.name);
                                    forceSkipShipping = isLocal;
                                    forceApplyShipping = isZone4;
                                    if (isLocal) {
                                      skipShippingFee = true;
                                      shippingFeeCtrl.text = '0';
                                    } else {
                                      if (isZone4) skipShippingFee = false;
                                      shippingFeeCtrl.text = skipShippingFee
                                          ? '0'
                                          : detected.defaultShippingFee.toStringAsFixed(0);
                                    }
                                    forceDeliveryToPartenaire = _isPartnerDeliveryZone(detected.name);
                                    if (forceDeliveryToPartenaire) {
                                      selectedDeliveryFeeChargedTo = DeliveryFeeChargedTo.partenaire;
                                    }
                                  });
                                }
                              });
                            }
                          }
                          return DropdownButtonFormField<String>(
                            key: ValueKey('zone_${selectedZoneId ?? 'none'}_${zones.length}'),
                            isExpanded: true,
                            value: zones.any((z) => z.id == selectedZoneId) ? selectedZoneId : null,
                            decoration: _formFieldDecoration(Icons.map_outlined, 'Zone *'),
                            items: zones.map((z) => DropdownMenuItem(value: z.id, child: Text(z.name))).toList(),
                            onChanged: (v) {
                              setDialogState(() {
                                selectedZoneId = v;
                                final zone = zones.firstWhere((z) => z.id == v);
                                deliveryFeeCtrl.text = zone.defaultDeliveryFee.toStringAsFixed(0);
                                final isLocal = _isLocalZone(zone.name);
                                final isZone4 = _isZone4(zone.name);
                                forceSkipShipping = isLocal;
                                forceApplyShipping = isZone4;
                                if (isLocal) {
                                  skipShippingFee = true;
                                  shippingFeeCtrl.text = '0';
                                } else {
                                  if (isZone4) skipShippingFee = false;
                                  shippingFeeCtrl.text = skipShippingFee ? '0' : zone.defaultShippingFee.toStringAsFixed(0);
                                }
                                forceDeliveryToPartenaire = _isPartnerDeliveryZone(zone.name);
                                if (forceDeliveryToPartenaire) {
                                  selectedDeliveryFeeChargedTo = DeliveryFeeChargedTo.partenaire;
                                }
                              });
                            },
                            validator: (v) => v == null ? 'Zone requise' : null,
                          );
                        },
                      ),
                      const SizedBox(height: 10),

                      // Product lignes list
                      if (selectedPartenaireId != null)
                        StreamBuilder<List<ProduitCatalogue>>(
                          stream: _catalogueService.getProduitsPartenaire(selectedPartenaireId!),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                              return const SizedBox(height: 32, child: Center(child: CupertinoActivityIndicator()));
                            }
                            final produits = snapshot.data ?? [];
                            if (produits.isEmpty) {
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.error.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.info_outline, size: 18, color: AppColors.error),
                                    SizedBox(width: 8),
                                    Expanded(child: Text('Aucun produit dans le catalogue', style: TextStyle(fontSize: 13, color: AppColors.error))),
                                  ],
                                ),
                              );
                            }

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Existing lignes
                                ...lignes.asMap().entries.map((entry) {
                                  final i = entry.key;
                                  final ligne = entry.value;
                                  return _buildLigneCard(
                                    ctx: ctx,
                                    index: i,
                                    ligne: ligne,
                                    produits: produits,
                                    onRemove: () => setDialogState(() => lignes.removeAt(i)),
                                    onUpdate: () => setDialogState(() {}),
                                  );
                                }),

                                // Add product button
                                OutlinedButton.icon(
                                  onPressed: () {
                                    setDialogState(() {
                                      lignes.add(_LigneDialogEntry(
                                        quantityCtrl: TextEditingController(text: '1'),
                                        priceCtrl: TextEditingController(),
                                      ));
                                    });
                                  },
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('Ajouter un produit'),
                                  style: OutlinedButton.styleFrom(
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),

                                // Total summary
                                if (lignes.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.06),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${lignes.length} produit${lignes.length > 1 ? 's' : ''}',
                                          style: const TextStyle(fontSize: 13, color: AppColors.tertiaryLabel),
                                        ),
                                        Text(
                                          formatCurrency(lignes.fold<double>(0, (sum, l) {
                                            final p = double.tryParse(l.priceCtrl.text) ?? 0;
                                            final q = int.tryParse(l.quantityCtrl.text) ?? 0;
                                            return sum + (p * q);
                                          })),
                                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.primary),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                      const SizedBox(height: 16),

                      // ── Section Frais ──────────────────────────────────
                      _formSectionLabel('FRAIS'),
                      const SizedBox(height: 6),
                      CupertinoListTile(
                        padding: EdgeInsets.zero,
                        title: const Text("Ne pas appliquer les frais d'expédition", style: TextStyle(fontSize: 13)),
                        additionalInfo: CupertinoSwitch(
                          value: skipShippingFee,
                          onChanged: (forceSkipShipping || forceApplyShipping)
                              ? null
                              : (value) {
                                  setDialogState(() {
                                    skipShippingFee = value;
                                    if (skipShippingFee) {
                                      shippingFeeCtrl.text = '0';
                                    } else if (selectedZoneId != null) {
                                      final matchingZones = dialogZones.where((z) => z.id == selectedZoneId);
                                      if (matchingZones.isNotEmpty) {
                                        shippingFeeCtrl.text = matchingZones.first.defaultShippingFee.toStringAsFixed(0);
                                      }
                                    }
                                  });
                                },
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Shipping fee charged to
                      DropdownButtonFormField<DeliveryFeeChargedTo>(
                        key: ValueKey('shipping_${selectedShippingFeeChargedTo?.name ?? 'none'}_$skipShippingFee'),
                        value: selectedShippingFeeChargedTo,
                        decoration: _formFieldDecoration(Icons.local_shipping_outlined, "Expédition (entrepôt→zone) *"),
                        items: DeliveryFeeChargedTo.values.map((v) => DropdownMenuItem(value: v, child: Text(v.label))).toList(),
                        onChanged: skipShippingFee ? null : (v) => selectedShippingFeeChargedTo = v,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: shippingFeeCtrl,
                        enabled: !skipShippingFee,
                        keyboardType: TextInputType.number,
                        decoration: _formFieldDecoration(null, "Frais d'expédition (FCFA) *"),
                      ),
                      const SizedBox(height: 10),

                      // Delivery fee charged to
                      DropdownButtonFormField<DeliveryFeeChargedTo>(
                        key: ValueKey('delivery_${selectedDeliveryFeeChargedTo?.name ?? 'none'}_$forceDeliveryToPartenaire'),
                        value: selectedDeliveryFeeChargedTo,
                        decoration: _formFieldDecoration(Icons.two_wheeler, 'Livraison (livreur→client) *'),
                        items: DeliveryFeeChargedTo.values.map((v) => DropdownMenuItem(value: v, child: Text(v.label))).toList(),
                        onChanged: forceDeliveryToPartenaire ? null : (v) => selectedDeliveryFeeChargedTo = v,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: deliveryFeeCtrl,
                        keyboardType: TextInputType.number,
                        decoration: _formFieldDecoration(null, 'Frais de livraison (FCFA) *'),
                      ),
                      const SizedBox(height: 16),

                      // ── Section Note ───────────────────────────────────
                      _formSectionLabel('NOTE'),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: noteCtrl,
                        maxLines: 2,
                        maxLength: 500,
                        decoration: _formFieldDecoration(Icons.note_outlined, 'Commentaire (optionnel)'),
                      ),
                      const SizedBox(height: 20),

                      // ── Submit ─────────────────────────────────────────
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () => _submitCommande(
                            ctx,
                            formKey,
                            nameCtrl: nameCtrl,
                            phoneCtrl: phoneCtrl,
                            phone2Ctrl: phone2Ctrl,
                            addressCtrl: addressCtrl,
                            landmarkCtrl: landmarkCtrl,
                            lignes: lignes,
                            partenaireId: selectedPartenaireId,
                            deliveryFeeChargedTo: selectedDeliveryFeeChargedTo,
                            shippingFeeChargedTo: selectedShippingFeeChargedTo,
                            skipShippingFee: skipShippingFee,
                            deliveryFeeCtrl: deliveryFeeCtrl,
                            shippingFeeCtrl: shippingFeeCtrl,
                            noteCtrl: noteCtrl,
                            zoneId: selectedZoneId,
                          ),
                          style: ElevatedButton.styleFrom(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Créer la commande', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.41)),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLigneCard({
    required BuildContext ctx,
    required int index,
    required _LigneDialogEntry ligne,
    required List<ProduitCatalogue> produits,
    required VoidCallback onRemove,
    required VoidCallback onUpdate,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.quaternaryLabel.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Produit ${index + 1}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel),
              ),
              if (index > 0)
                IconButton(
                  icon: const Icon(Icons.close, size: 18, color: AppColors.error),
                  onPressed: onRemove,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<ProduitCatalogue>(
            value: produits.contains(ligne.selectedProduct) ? ligne.selectedProduct : null,
            isExpanded: true,
            decoration: _formFieldDecoration(Icons.shopping_bag_outlined, 'Produit *'),
            items: produits
                .map((p) => DropdownMenuItem(value: p, child: Text('${p.nom} (stock: ${p.stockDisponible})')))
                .toList(),
            onChanged: (v) {
              ligne.selectedProduct = v;
              if (v != null) ligne.priceCtrl.text = v.prix.toStringAsFixed(0);
              onUpdate();
            },
            validator: (v) => v == null ? 'Produit requis' : null,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: ligne.quantityCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _formFieldDecoration(null, 'Quantité *'),
                  validator: (v) {
                    final q = int.tryParse(v ?? '');
                    return q == null || q < 1 ? 'Min 1' : null;
                  },
                  onChanged: (_) {
                    onUpdate();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: ligne.priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _formFieldDecoration(null, 'Prix unitaire (FCFA) *'),
                  validator: (v) {
                    final p = double.tryParse(v ?? '');
                    return p == null || p <= 0 ? 'Prix invalide' : null;
                  },
                  onChanged: (_) => onUpdate(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _formFieldDecoration(IconData? icon, String label) {
    return InputDecoration(
      labelText: label,
      prefixIcon: icon != null ? Icon(icon, size: 20) : null,
      filled: true,
      fillColor: Colors.grey.shade50,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
    );
  }

  Widget _formSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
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

  Future<void> _submitCommande(
    BuildContext ctx,
    GlobalKey<FormState> formKey, {
    required TextEditingController nameCtrl,
    required TextEditingController phoneCtrl,
    required TextEditingController phone2Ctrl,
    required TextEditingController addressCtrl,
    required TextEditingController landmarkCtrl,
    required List<_LigneDialogEntry> lignes,
    required String? partenaireId,
    required DeliveryFeeChargedTo? deliveryFeeChargedTo,
    required DeliveryFeeChargedTo? shippingFeeChargedTo,
    required bool skipShippingFee,
    required TextEditingController deliveryFeeCtrl,
    required TextEditingController shippingFeeCtrl,
    required TextEditingController noteCtrl,
    required String? zoneId,
  }) async {
    if (!formKey.currentState!.validate() ||
        zoneId == null ||
        partenaireId == null ||
        lignes.isEmpty) {
      if (lignes.isEmpty && mounted) {
        showSnackBar(context, 'Ajoutez au moins un produit', isError: true);
      }
      return;
    }

    // Validate each ligne has a product
    for (final ligne in lignes) {
      if (ligne.selectedProduct == null) {
        if (mounted) showSnackBar(context, 'Sélectionnez un produit pour chaque ligne', isError: true);
        return;
      }
    }

    final appState = context.read<AppState>();
    final deliveryFee = double.tryParse(deliveryFeeCtrl.text) ?? 0;
    final shippingFee = skipShippingFee
        ? 0.0
        : (double.tryParse(shippingFeeCtrl.text) ?? 0);
    final charged = deliveryFeeChargedTo ?? DeliveryFeeChargedTo.client;
    final shippingCharged = shippingFeeChargedTo ?? DeliveryFeeChargedTo.client;

    // Build LigneCommande list
    final commandeLignes = lignes.map((l) {
      final q = int.parse(l.quantityCtrl.text);
      final prixUnitaire = double.parse(l.priceCtrl.text);
      return LigneCommande(
        produitId: l.selectedProduct!.id,
        produitNom: l.selectedProduct!.nom,
        produitPhotoUrl: l.selectedProduct!.photoUrl,
        quantite: q,
        prixUnitaire: prixUnitaire,
      );
    }).toList();

    final sousTotal = commandeLignes.fold<double>(0, (sum, l) => sum + l.sousTotal);
    // totalAmount = ce que paie le client
    final totalAmount =
        sousTotal +
        (charged == DeliveryFeeChargedTo.client ? deliveryFee : 0) +
        (shippingCharged == DeliveryFeeChargedTo.client ? shippingFee : 0);
    final now = DateTime.now();

    final commande = Commande(
      id: '',
      partenaireId: partenaireId,
      closeuseId: appState.userId,
      closeuseNom: appState.currentUser?.displayName,
      client: ClientInfo(
        name: nameCtrl.text.trim(),
        phone: phoneCtrl.text.trim(),
        phoneSecondary: phone2Ctrl.text.trim().isNotEmpty
            ? phone2Ctrl.text.trim()
            : null,
        address: addressCtrl.text.trim(),
        landmark: landmarkCtrl.text.trim().isNotEmpty
            ? landmarkCtrl.text.trim()
            : null,
      ),
      lignes: commandeLignes,
      legacyProduitId: commandeLignes.first.produitId,
      legacyProduitNom: commandeLignes.first.produitNom,
      legacyProduitPhotoUrl: commandeLignes.first.produitPhotoUrl,
      legacyQuantity: commandeLignes.fold(0, (sum, l) => sum + l.quantite),
      legacyPrice: sousTotal,
      deliveryFee: deliveryFee,
      deliveryFeeChargedTo: charged,
      shippingFee: shippingFee,
      shippingFeeChargedTo: shippingCharged,
      totalAmount: totalAmount,
      zoneId: zoneId,
      note: noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : null,
      createdAt: now,
      updatedAt: now,
    );

    try {
      await _commandeService.createCommande(commande, appState.userId);
      if (ctx.mounted) Navigator.pop(ctx);
      if (mounted) showSnackBar(context, 'Commande créée avec succès');
    } catch (e) {
      if (mounted) showSnackBar(context, 'Erreur: $e', isError: true);
    }
  }

  bool _isLocalZone(String zoneName) {
    final n = zoneName.trim().toLowerCase();
    return n.startsWith('zone 1') || n.startsWith('zone 2') || n.startsWith('zone 3');
  }

  bool _isPartnerDeliveryZone(String zoneName) {
    final n = zoneName.trim().toLowerCase();
    return n.startsWith('zone 1') ||
        n.startsWith('zone 2') ||
        n.startsWith('zone 3') ||
        n.startsWith('zone 4');
  }

  bool _isZone4(String zoneName) {
    return zoneName.trim().toLowerCase().startsWith('zone 4');
  }
}

// ── Enum période filtre ────────────────────────────────────────────────────────

class _LigneDialogEntry {
  ProduitCatalogue? selectedProduct;
  final TextEditingController quantityCtrl;
  final TextEditingController priceCtrl;

  _LigneDialogEntry({
    this.selectedProduct,
    required this.quantityCtrl,
    required this.priceCtrl,
  });
}

enum _PeriodFilter {
  all,
  today,
  week;

  String get label {
    switch (this) {
      case _PeriodFilter.all:
        return 'Toutes';
      case _PeriodFilter.today:
        return "Aujourd'hui";
      case _PeriodFilter.week:
        return '7 derniers jours';
    }
  }
}
