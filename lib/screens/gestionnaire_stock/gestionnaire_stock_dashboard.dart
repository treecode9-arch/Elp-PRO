import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../providers/commande_cache_provider.dart';
import '../../services/commande_service.dart';
import '../../services/catalogue_service.dart';
import '../../services/partenaire_service.dart';
import '../../services/stock_service.dart';
import '../../services/user_service.dart';
import '../../models/commande.dart';
import '../../models/enums.dart';
import '../../models/produit_catalogue.dart';
import '../../models/mouvement_stock.dart';
import '../../models/demande_reappro.dart';
import '../../models/user.dart';
import '../../models/partenaire.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/shimmer_loading.dart';
import '../../widgets/app_lifecycle_mixin.dart';
import '../../utils/helpers.dart';
import '../../services/livreur_stock_service.dart';
import '../../services/stock_gestionnaire_service.dart';
import '../../models/stock_gestionnaire.dart';
import '../../models/stock_livreur.dart';
import '../../config/app_constants.dart';
import '../shared/commande_detail_screen.dart';

class GestionnaireStockDashboard extends StatefulWidget {
  const GestionnaireStockDashboard({super.key});

  @override
  State<GestionnaireStockDashboard> createState() =>
      _GestionnaireStockDashboardState();
}

class _GestionnaireStockDashboardState extends State<GestionnaireStockDashboard>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver, AppLifecycleRestorationMixin {
  final CommandeService _commandeService = CommandeService();
  final CatalogueService _catalogueService = CatalogueService();
  final PartenaireService _partenaireService = PartenaireService();
  final StockService _stockService = StockService();
  final LivreurStockService _livreurStockService = LivreurStockService();
  final StockGestionnaireService _stockGestionnaireService = StockGestionnaireService();

  int _currentIndex = 0;
  int _commandeSegIndex = 0; // 0 = À préparer, 1 = Retours
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  CommandeStatus? _commandeStatusFilter;
  _GestPeriodFilter _commandePeriodFilter = _GestPeriodFilter.all;

  static const _allNavItems = [
    _NavItem(icon: Icons.inventory_2_outlined, activeIcon: Icons.inventory_2, label: 'Commandes'),
    _NavItem(icon: Icons.warehouse_outlined, activeIcon: Icons.warehouse, label: 'Stock'),
    _NavItem(icon: Icons.assignment_outlined, activeIcon: Icons.assignment, label: 'Réappro'),
    _NavItem(icon: Icons.person_outline, activeIcon: Icons.person, label: 'Profil'),
  ];

  List<_NavItem> get _navItems {
    final isAdmin = context.read<AppState>().userRole == UserRole.admin;
    return isAdmin ? _allNavItems.sublist(0, 3) : _allNavItems;
  }

  // ── State Restoration Methods ─────────────────────────────────────────────

  @override
  String get restorationKey => 'gestionnaire_stock';

  @override
  Future<Map<String, dynamic>> onSaveState() async {
    return {
      'tabIndex': _currentIndex,
      'searchQuery': _searchQuery,
      'commandeSegIndex': _commandeSegIndex,
      'commandeStatusFilter': _commandeStatusFilter?.name,
      'commandePeriodFilter': _commandePeriodFilter.name,
    };
  }

  @override
  Future<void> onRestoreState(Map<String, dynamic> state) async {
    setState(() {
      _currentIndex = state['tabIndex'] ?? 0;
      _commandeSegIndex = state['commandeSegIndex'] ?? 0;
      _searchQuery = state['searchQuery'] ?? '';
      _searchCtrl.text = _searchQuery;
      
      if (state['commandeStatusFilter'] != null) {
        try {
          _commandeStatusFilter = CommandeStatus.values.byName(state['commandeStatusFilter']);
        } catch (e) {
          _commandeStatusFilter = null;
        }
      }
      
      if (state['commandePeriodFilter'] != null) {
        try {
          _commandePeriodFilter = _GestPeriodFilter.values.byName(state['commandePeriodFilter']);
        } catch (e) {
          _commandePeriodFilter = _GestPeriodFilter.all;
        }
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    initRestoration();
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

  List<Commande> _filterCommandes(List<Commande> commandes) {
    var result = commandes;
    if (_commandePeriodFilter != _GestPeriodFilter.all) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      result = result.where((c) {
        switch (_commandePeriodFilter) {
          case _GestPeriodFilter.today:
            return c.createdAt.isAfter(today);
          case _GestPeriodFilter.week:
            return c.createdAt.isAfter(today.subtract(const Duration(days: 7)));
          case _GestPeriodFilter.all:
            return true;
        }
      }).toList();
    }
    if (_commandeStatusFilter != null) {
      result = result.where((c) => c.status == _commandeStatusFilter).toList();
    }
    if (_searchQuery.isNotEmpty) {
      result = result.where((c) {
        return c.client.name.toLowerCase().contains(_searchQuery) ||
            c.client.phone.toLowerCase().contains(_searchQuery) ||
            c.produitNom.toLowerCase().contains(_searchQuery);
      }).toList();
    }
    return result;
  }

  Widget _buildSearchBar() {
    final isWide = _isWide;
    return Padding(
      padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 12, isWide ? 32 : 16, 4),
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
          onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
          decoration: InputDecoration(
            hintText: 'Rechercher client, produit...',
            hintStyle: const TextStyle(color: AppColors.quaternaryLabel, fontSize: 14),
            prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.quaternaryLabel),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 18, color: AppColors.quaternaryLabel),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _searchQuery = '');
                    },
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
    );
  }

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  String? _adminSelectedPartenaireId;

  /// Retourne le partenaireId effectif (admin override ou normal)
  String _getEffectivePartenaireId(AppState appState) {
    if (appState.userRole == UserRole.admin) {
      return _adminSelectedPartenaireId ?? '';
    }
    return appState.partenaireId;
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final isAdminUser = appState.userRole == UserRole.admin;
    final partenaires = appState.partenaireIds;
    final partenaireActif = isAdminUser
        ? (_adminSelectedPartenaireId ?? '')
        : appState.partenaireId;
    final isWide = _isWide;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Row(
          children: [
            // ── Side rail (desktop only) ──────────────────────────
            if (isWide)
              _buildSideRail(partenaires, partenaireActif, appState),

            // ── Main content ──────────────────────────────────────
            Expanded(
              child: Column(
                children: [
                  // ── Header bar ─────────────────────────────────
                  if (!isWide) _buildMobileAppBar(partenaires, partenaireActif, appState),
                  if (isWide) _buildDesktopHeader(partenaireActif),

                  // ── Tab content ────────────────────────────────
                  Expanded(child: _buildCurrentTab()),
                ],
              ),
            ),
          ],
        ),
      ),
      // ── Bottom nav (mobile only) ──────────────────────────────
      bottomNavigationBar: !isWide
          ? _GestionnaireNavBar(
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
        return _buildCommandesTab();
      case 1:
        return _buildStockTab();
      case 2:
        return _buildReapproTab();
      case 3:
      default:
        final isAdmin = context.read<AppState>().userRole == UserRole.admin;
        return isAdmin ? _buildReapproTab() : _buildProfile();
    }
  }

  // ── Desktop side rail ──────────────────────────────────────────────────────


  Widget _buildSideRail(List<String> partenaires, String partenaireActif, AppState appState) {
    return Container(
      width: 220,
      color: Colors.white,
      child: Column(
        children: [
          const SizedBox(height: 24),
          // Logo area
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.warehouse_outlined, size: 20, color: AppColors.primary),
                ),
                const SizedBox(width: 10),
                const Flexible(
                  child: Text(
                    'Stock',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -0.41),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Nav items
          ...List.generate(_navItems.length, (i) {
            final item = _navItems[i];
            final isActive = i == _currentIndex;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Material(
                color: isActive ? AppColors.primary.withValues(alpha: 0.08) : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _changeTab(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Icon(
                          isActive ? item.activeIcon : item.icon,
                          size: 20,
                          color: isActive ? AppColors.primary : AppColors.quaternaryLabel,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                            color: isActive ? AppColors.primary : AppColors.tertiaryLabel,
                            letterSpacing: -0.41,
                          ),
                        ),
                      ],
                    ),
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
              final partenairesActifs = snapshot.data ?? const <Partenaire>[];
              final nameById = {for (final p in partenairesActifs) p.id: p.name};
              final isAdminUser = appState.userRole == UserRole.admin;
              // Admin voit tous les partenaires, gestionnaire voit les siens
              final activeIds = isAdminUser
                  ? partenairesActifs.map((p) => p.id).toList()
                  : partenaires.where((id) => nameById.containsKey(id)).toList();
              // Auto-select first partenaire for admin if none selected
              if (isAdminUser && _adminSelectedPartenaireId == null && activeIds.isNotEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _adminSelectedPartenaireId = activeIds.first);
                });
              }
              if (activeIds.length <= 1 && !isAdminUser) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: PopupMenuButton<String>(
                  tooltip: 'Changer de partenaire',
                  position: PopupMenuPosition.under,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onSelected: (id) {
                    if (isAdminUser) {
                      setState(() => _adminSelectedPartenaireId = id);
                    } else {
                      appState.setPartenaireActif(id);
                    }
                  },
                  itemBuilder: (_) => activeIds
                      .map((id) => PopupMenuItem<String>(
                            value: id,
                            child: Row(
                              children: [
                                if (id == partenaireActif)
                                  const Padding(
                                    padding: EdgeInsets.only(right: 6),
                                    child: Icon(Icons.check, size: 16, color: AppColors.primary),
                                  ),
                                Flexible(
                                  child: Text(
                                    nameById[id] ?? id,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ))
                      .toList(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Row(
                      children: [
                        const Icon(Icons.business, size: 18, color: AppColors.tertiaryLabel),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            nameById[activeIds.contains(partenaireActif) ? partenaireActif : (activeIds.isNotEmpty ? activeIds.first : '')] ?? 'Sélectionner un partenaire',
                            style: const TextStyle(fontSize: 13, color: AppColors.tertiaryLabel),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.swap_horiz, size: 16, color: AppColors.quaternaryLabel),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          // Notifications
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.pushNamed(context, '/notifications'),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.notifications_outlined, size: 20, color: AppColors.quaternaryLabel),
                    const SizedBox(width: 10),
                    const Text(
                      'Notifications',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.tertiaryLabel, letterSpacing: -0.41),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // ── Mobile app bar ─────────────────────────────────────────────────────────

  Widget _buildMobileAppBar(List<String> partenaires, String partenaireActif, AppState appState) {
    final isAdminUser = appState.userRole == UserRole.admin;
    return Container(
      color: Colors.white,
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 16, top: 12, bottom: 8),
              child: Text(
                isAdminUser ? 'Gestion de stock' : 'Gestionnaire de stock',
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.41, color: AppColors.label),
              ),
            ),
          ),
          if (partenaires.length > 1 || isAdminUser)
            StreamBuilder<List<Partenaire>>(
              stream: _partenaireService.getActivePartenaires(),
              builder: (context, snapshot) {
                final partenairesActifs = snapshot.data ?? const <Partenaire>[];
                final nameById = {for (final p in partenairesActifs) p.id: p.name};
                final displayIds = isAdminUser
                    ? partenairesActifs.map((p) => p.id).toList()
                    : partenaires;
                if (displayIds.isEmpty) return const SizedBox.shrink();
                return PopupMenuButton<String>(
                  tooltip: 'Changer de partenaire',
                  icon: const Icon(Icons.business, size: 22),
                  onSelected: (id) {
                    if (isAdminUser) {
                      setState(() => _adminSelectedPartenaireId = id);
                    } else {
                      appState.setPartenaireActif(id);
                    }
                  },
                  itemBuilder: (_) => displayIds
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
          if (!isAdminUser)
            IconButton(
              icon: const Icon(Icons.notifications_outlined, size: 22),
              onPressed: () => Navigator.pushNamed(context, '/notifications'),
            ),
          if (isAdminUser)
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  // ── Desktop header ─────────────────────────────────────────────────────────

  Widget _buildDesktopHeader(String partenaireActif) {
    final titles = ['Commandes', 'Stock', 'Réapprovisionnement', 'Profil'];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              titles[_currentIndex],
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.41, color: AppColors.label),
            ),
          ),
        ],
      ),
    );
  }

  // ── Onglet Commandes ───────────────────────────────────────────────────────

  void _showCommandeFilterSheet() {
    CommandeStatus? tempStatus = _commandeStatusFilter;
    _GestPeriodFilter tempPeriod = _commandePeriodFilter;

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
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    width: 40, height: 4,
                    decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Filtres', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.41)),
                    TextButton(
                      onPressed: () => setSheet(() { tempStatus = null; tempPeriod = _GestPeriodFilter.all; }),
                      child: const Text('Réinitialiser', style: TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('PÉRIODE', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5)),
                const SizedBox(height: 8),
                CupertinoSlidingSegmentedControl<_GestPeriodFilter>(
                  groupValue: tempPeriod,
                  onValueChanged: (v) => setSheet(() => tempPeriod = v ?? _GestPeriodFilter.all),
                  children: {
                    for (final p in _GestPeriodFilter.values)
                      p: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(p.label, style: const TextStyle(fontSize: 13))),
                  },
                ),
                const SizedBox(height: 20),
                const Text('STATUT', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8, runSpacing: 6,
                  children: [
                    _gestFilterChip('Tous', tempStatus == null, () => setSheet(() => tempStatus = null)),
                    ...CommandeStatus.values.map(
                      (s) => _gestFilterChip(s.label, tempStatus == s, () => setSheet(() => tempStatus = s)),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity, height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() { _commandeStatusFilter = tempStatus; _commandePeriodFilter = tempPeriod; });
                      Navigator.pop(ctx);
                    },
                    style: ElevatedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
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

  Widget _gestFilterChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.secondaryFill,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: selected ? Colors.white : AppColors.secondaryLabel)),
      ),
    );
  }

  Widget _buildCommandesTab() {
    final isWide = _isWide;
    final hasFilter = _commandeStatusFilter != null || _commandePeriodFilter != _GestPeriodFilter.all;
    return Column(
      children: [
        // Barre de recherche + bouton filtre
        Padding(
          padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 12, isWide ? 32 : 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 1))],
                  ),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
                    decoration: InputDecoration(
                      hintText: 'Rechercher client, produit…',
                      hintStyle: const TextStyle(color: AppColors.quaternaryLabel, fontSize: 14),
                      prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.quaternaryLabel),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(icon: const Icon(Icons.clear, size: 18, color: AppColors.quaternaryLabel), onPressed: () { _searchCtrl.clear(); setState(() => _searchQuery = ''); })
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      filled: true, fillColor: Colors.transparent,
                    ),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 1))],
                ),
                child: Stack(
                  children: [
                    IconButton(
                      icon: Icon(Icons.tune, color: hasFilter ? AppColors.primary : AppColors.tertiaryLabel),
                      onPressed: () => _showCommandeFilterSheet(),
                      tooltip: 'Filtres',
                    ),
                    if (hasFilter)
                      Positioned(right: 8, top: 8, child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.error, shape: BoxShape.circle))),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Chips filtres actifs
        if (hasFilter)
          Padding(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 2, isWide ? 32 : 16, 0),
            child: Row(
              children: [
                if (_commandePeriodFilter != _GestPeriodFilter.all)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(_commandePeriodFilter.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                        const SizedBox(width: 4),
                        GestureDetector(onTap: () => setState(() => _commandePeriodFilter = _GestPeriodFilter.all), child: const Icon(Icons.close, size: 14, color: AppColors.primary)),
                      ]),
                    ),
                  ),
                if (_commandeStatusFilter != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(_commandeStatusFilter!.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                      const SizedBox(width: 4),
                      GestureDetector(onTap: () => setState(() => _commandeStatusFilter = null), child: const Icon(Icons.close, size: 14, color: AppColors.primary)),
                    ]),
                  ),
              ],
            ),
          ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 8),
          child: CupertinoSlidingSegmentedControl<int>(
            groupValue: _commandeSegIndex,
            onValueChanged: (i) => setState(() => _commandeSegIndex = i!),
            children: const {
              0: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('À préparer'),
              ),
              1: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('Retours'),
              ),
            },
          ),
        ),
        Expanded(
          child: _commandeSegIndex == 0
              ? _buildAPreparerList()
              : _buildRetoursList(),
        ),
      ],
    );
  }

  Widget _buildAPreparerList() {
    final partenaireId = _getEffectivePartenaireId(context.watch<AppState>());
    if (partenaireId.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.business_outlined,
        title: 'Aucun partenaire associé',
      );
    }
    return Builder(
      builder: (context) {
        final cache = context.watch<CommandeCacheProvider>();
        final cacheKey = CommandeCacheProvider.keyPartenaire(partenaireId);
        cache.subscribeByPartenaire(partenaireId);

        if (!cache.isReady(cacheKey)) {
          return const CommandeListShimmer(itemCount: 5);
        }
        final all = cache.get(cacheKey);
        final commandes = _filterCommandes(
          all.where(
            (c) =>
                c.status == CommandeStatus.enAttente ||
                c.status == CommandeStatus.priseEnCharge ||
                c.status == CommandeStatus.enCours ||
                c.status == CommandeStatus.enAttentePaiement,
          ).toList(),
        );
        if (commandes.isEmpty && _searchQuery.isEmpty) {
          return const EmptyStateWidget(
            icon: Icons.inventory_2_outlined,
            title: 'Aucune commande à préparer',
            subtitle: 'Les nouvelles commandes apparaîtront ici',
          );
        }
        if (commandes.isEmpty) {
          return const EmptyStateWidget(
            icon: Icons.search_off,
            title: 'Aucun résultat',
            subtitle: 'Essayez un autre terme de recherche',
          );
        }
        return _buildDesktopList(
          itemCount: commandes.length,
          itemBuilder: (_, i) => _CommandeCard(commande: commandes[i]),
        );
      },
    );
  }

  Widget _buildRetoursList() {
    final partenaireId = _getEffectivePartenaireId(context.watch<AppState>());
    if (partenaireId.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.business_outlined,
        title: 'Aucun partenaire associé',
      );
    }
    return Builder(
      builder: (context) {
        final cache = context.watch<CommandeCacheProvider>();
        final cacheKey = CommandeCacheProvider.keyPartenaire(partenaireId);
        cache.subscribeByPartenaire(partenaireId);

        if (!cache.isReady(cacheKey)) {
          return const CommandeListShimmer(itemCount: 5);
        }
        final all = cache.get(cacheKey);
        final commandes = _filterCommandes(
          all.where((c) => c.status == CommandeStatus.retournee).toList(),
        );
        if (commandes.isEmpty && _searchQuery.isEmpty) {
          return const EmptyStateWidget(
            icon: Icons.undo_outlined,
            title: 'Aucun retour en attente',
          );
        }
        if (commandes.isEmpty) {
          return const EmptyStateWidget(
            icon: Icons.search_off,
            title: 'Aucun résultat',
            subtitle: 'Essayez un autre terme de recherche',
          );
        }
        return _buildDesktopList(
          itemCount: commandes.length,
          itemBuilder: (_, i) => _CommandeCard(commande: commandes[i]),
        );
      },
    );
  }

  // ── Onglet Stock ───────────────────────────────────────────────────────────

  Widget _buildStockTab() {
    final appState = context.watch<AppState>();
    final gestionnaireId = appState.userId;
    final isAdminUser = appState.userRole == UserRole.admin;
    final partenaireId = _getEffectivePartenaireId(appState);
    // Admin voit TOUT le stock du partenaire (toutes allocations confondues),
    // sans avoir besoin d'être lui-même assigné. Le gestionnaire de stock
    // voit uniquement les allocations qui lui sont attribuées.
    final stockStream = isAdminUser
        ? _stockGestionnaireService.getStockPartenaire(partenaireId)
        : _stockGestionnaireService.getStockGestionnaire(
            gestionnaireId,
            partenaireId: partenaireId,
          );
    return Column(
      key: ValueKey('stockTab_$partenaireId'),
      children: [
        _buildSearchBar(),
        Expanded(
          child: StreamBuilder<List<StockGestionnaire>>(
            key: ValueKey('gestStock_${isAdminUser ? 'admin' : gestionnaireId}_$partenaireId'),
            stream: stockStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const CommandeListShimmer(itemCount: 5);
              }
              final stocks = snapshot.data ?? [];
              if (stocks.isEmpty) {
                if (_searchQuery.isNotEmpty) {
                  return const EmptyStateWidget(
                    icon: Icons.search_off,
                    title: 'Aucun résultat',
                    subtitle: 'Essayez un autre terme de recherche',
                  );
                }
                return EmptyStateWidget(
                  icon: Icons.warehouse_outlined,
                  title: 'Aucun stock alloué',
                  subtitle: isAdminUser
                      ? 'Aucune allocation de stock pour ce partenaire'
                      : 'L\'admin doit vous allouer du stock',
                );
              }
              return StreamBuilder<List<ProduitCatalogue>>(
                stream: _catalogueService.getProduitsPartenaire(partenaireId),
                builder: (context, catSnap) {
                  final activeProduitIds = catSnap.data?.map((p) => p.id).toSet();
                  var filtered = stocks.toList();
                  if (activeProduitIds != null) {
                    filtered = filtered.where((s) => activeProduitIds.contains(s.produitId)).toList();
                  }
                  if (_searchQuery.isNotEmpty) {
                    filtered = filtered.where((s) => s.produitNom.toLowerCase().contains(_searchQuery)).toList();
                  }
                  if (filtered.isEmpty) {
                    if (_searchQuery.isNotEmpty) {
                      return const EmptyStateWidget(
                        icon: Icons.search_off,
                        title: 'Aucun résultat',
                        subtitle: 'Essayez un autre terme de recherche',
                      );
                    }
                    return EmptyStateWidget(
                      icon: Icons.warehouse_outlined,
                      title: 'Aucun stock alloué',
                      subtitle: isAdminUser
                          ? 'Aucune allocation de stock pour ce partenaire'
                          : 'L\'admin doit vous allouer du stock',
                    );
                  }
                  // Pour l'admin, afficher le nom du gestionnaire détenteur
                  // de chaque allocation pour distinguer les sources.
                  if (isAdminUser) {
                    return StreamBuilder<List<AppUser>>(
                      stream: UserService().getUsersByRole(UserRole.gestionnaireStock),
                      builder: (context, gSnap) {
                        final nameById = <String, String>{
                          for (final u in (gSnap.data ?? const <AppUser>[]))
                            u.id: u.displayName,
                        };
                        return _buildDesktopList(
                          itemCount: filtered.length,
                          itemBuilder: (_, i) {
                            final s = filtered[i];
                            return _StockGestionnaireCard(
                              stock: s,
                              onHistorique: () => _showHistoriqueDialogAllocated(s),
                              gestionnaireNom: nameById[s.gestionnaireId],
                            );
                          },
                        );
                      },
                    );
                  }
                  return _buildDesktopList(
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final s = filtered[i];
                      return _StockGestionnaireCard(
                        stock: s,
                        onHistorique: () => _showHistoriqueDialogAllocated(s),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  int _reapproSegIndex = 0; // 0 = Demandes, 1 = Stocks livreurs

  Widget _buildReapproTab() {
    final partenaireId = _getEffectivePartenaireId(context.watch<AppState>());
    final isWide = _isWide;
    if (partenaireId.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.business_outlined,
        title: 'Aucun partenaire associé',
      );
    }
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 8),
          child: CupertinoSlidingSegmentedControl<int>(
            groupValue: _reapproSegIndex,
            onValueChanged: (i) => setState(() => _reapproSegIndex = i!),
            children: const {
              0: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('Demandes'),
              ),
              1: Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('Stocks livreurs'),
              ),
            },
          ),
        ),
        Expanded(
          child: _reapproSegIndex == 0
              ? _buildDemandesList(partenaireId)
              : _buildStocksLivreursList(partenaireId),
        ),
      ],
    );
  }

  Widget _buildDemandesList(String partenaireId) {
    final isWide = _isWide;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 12, isWide ? 32 : 16, 0),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Demandes des livreurs',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5),
                ),
              ),
              TextButton.icon(
                onPressed: () => _showAttribuerStockInitialDialog(partenaireId),
                icon: const Icon(Icons.add_box_outlined, size: 16),
                label: const Text('Attribuer stock', style: TextStyle(fontSize: 13)),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<DemandeReappro>>(
            stream: _livreurStockService.watchDemandesByPartenaire(partenaireId),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const CommandeListShimmer(itemCount: 5);
              }
              final demandes = snapshot.data ?? [];
              if (demandes.isEmpty) {
                return const EmptyStateWidget(
                  icon: Icons.assignment_outlined,
                  title: 'Aucune demande',
                  subtitle: 'Les demandes de réappro apparaîtront ici.',
                );
              }
              return _buildDesktopList(
                itemCount: demandes.length,
                itemBuilder: (context, index) {
                  final d = demandes[index];
                  final canProcess = d.status == DemandeReapproStatus.enAttente;
                  final statusColor = d.status == DemandeReapproStatus.enAttente
                      ? AppColors.warning
                      : d.status == DemandeReapproStatus.validee
                          ? AppColors.success
                          : AppColors.tertiaryLabel;
                  return Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Material(
                      color: Colors.transparent,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.assignment_outlined, size: 20, color: statusColor),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${d.produitNom}',
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.41),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${d.livreurNom} · Demandé: ${d.quantiteDemandee} · Servi: ${d.quantiteServie}',
                                    style: const TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
                                  ),
                                ],
                              ),
                            ),
                            if (canProcess)
                              TextButton(
                                onPressed: () => _showTraiterDemandeDialog(d),
                                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                                child: const Text('Traiter', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  d.status.label,
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: statusColor),
                                ),
                              ),
                          ],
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

  Widget _buildStocksLivreursList(String partenaireId) {
    return StreamBuilder<List<AppUser>>(
      stream: UserService().getLivreursByPartenaire(partenaireId),
      builder: (context, userSnap) {
        if (userSnap.connectionState == ConnectionState.waiting) {
          return const CommandeListShimmer(itemCount: 5);
        }
        final livreurs = userSnap.data ?? [];
        if (livreurs.isEmpty) {
          return const EmptyStateWidget(
            icon: Icons.delivery_dining,
            title: 'Aucun livreur',
          );
        }
        return StreamBuilder<List<StockLivreur>>(
          stream: _livreurStockService.watchAllStocksByPartenaire(partenaireId),
          builder: (context, stockSnap) {
            if (stockSnap.connectionState == ConnectionState.waiting) {
              return const CommandeListShimmer(itemCount: 5);
            }
            final stocks = stockSnap.data ?? [];
            return _buildDesktopList(
              itemCount: livreurs.length,
              itemBuilder: (context, index) {
                final livreur = livreurs[index];
                final stocksLivreur = stocks
                    .where((s) => s.livreurId == livreur.id)
                    .toList();
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      childrenPadding: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
                      title: Text(
                        livreur.displayName,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.41),
                      ),
                      subtitle: Text(
                        '${stocksLivreur.length} produit(s)',
                        style: const TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
                      ),
                      children: stocksLivreur.isEmpty
                          ? const [
                              Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Text('Aucun stock attribué', style: TextStyle(fontSize: 13, color: AppColors.quaternaryLabel)),
                              ),
                            ]
                          : stocksLivreur
                              .map(
                                (s) => Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              s.produitNom,
                                              style: const TextStyle(fontSize: 14),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: (s.isLowStock ? AppColors.warning : AppColors.success).withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '${s.quantite}',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: s.isLowStock ? AppColors.warning : AppColors.success,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      if (s.quantite > 0)
                                        IconButton(
                                          onPressed: () => _showRetirerStockDialog(livreur, s),
                                          icon: const Icon(Icons.remove_circle_outline, size: 20),
                                          color: AppColors.error,
                                          tooltip: 'Retirer du stock',
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        ),
                                    ],
                                  ),
                                ),
                              )
                              .toList(),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _showRetirerStockDialog(AppUser livreur, StockLivreur stock) {
    final qtyCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    // Les réservations ont été supprimées : tout le monde peut retirer
    // jusqu'au stock total du livreur.
    final maxRetrait = stock.quantite;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Retirer du stock', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${stock.produitNom} — ${livreur.displayName}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 4),
              Text(
                'Stock: ${stock.quantite}',
                style: const TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Quantité à retirer',
                  hintText: 'Max $maxRetrait',
                  filled: true,
                  fillColor: AppColors.secondaryFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                ),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  if (n == null || n <= 0) return 'Quantité invalide';
                  if (n > maxRetrait) {
                    return 'Maximum $maxRetrait';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: noteCtrl,
                decoration: InputDecoration(
                  labelText: 'Raison du retrait (optionnel)',
                  filled: true,
                  fillColor: AppColors.secondaryFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                // Le gestionnaireId à recréditer est celui qui avait ravitaillé
                // le livreur (stocké sur le doc stock_livreurs), pas l'admin
                // qui clique. Fallback sur le user courant si la valeur n'est
                // pas présente (anciens documents).
                final currentUserId = context.read<AppState>().userId;
                final gestionnaireACrediter =
                    stock.gestionnaireId.isNotEmpty ? stock.gestionnaireId : currentUserId;
                await _livreurStockService.retirerStockLivreur(
                  partenaireId: stock.partenaireId,
                  livreurId: livreur.id,
                  livreurNom: livreur.displayName,
                  produitId: stock.produitId,
                  produitNom: stock.produitNom,
                  quantite: int.parse(qtyCtrl.text.trim()),
                  gestionnaireId: gestionnaireACrediter,
                  note: noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : null,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) showSnackBar(context, '${qtyCtrl.text.trim()} × ${stock.produitNom} retiré(s) de ${livreur.displayName}');
              } catch (e) {
                if (mounted) showSnackBar(context, '$e', isError: true);
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
  }

  void _showTraiterDemandeDialog(DemandeReappro demande) {
    final qtyCtrl = TextEditingController(
      text: '${demande.quantiteDemandee}',
    );
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final gestionnaireId = context.read<AppState>().userId;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('Traiter — ${demande.produitNom}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${demande.livreurNom} demande ${demande.quantiteDemandee}',
                ),
              ),
              const SizedBox(height: 10),
              // Show gestionnaire allocation
              FutureBuilder<StockGestionnaire?>(
                future: _stockGestionnaireService.getAllocation(gestionnaireId, demande.produitId),
                builder: (context, snap) {
                  if (!snap.hasData || snap.data == null) return const SizedBox.shrink();
                  final alloc = snap.data!;
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Votre stock dispo', style: TextStyle(fontSize: 13, color: AppColors.tertiaryLabel)),
                        Text(
                          '${alloc.quantiteDisponible}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: alloc.isLowStock ? AppColors.error : AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Quantité servie (0 = refus)',
                  filled: true,
                  fillColor: AppColors.secondaryFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                ),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  if (n == null || n < 0) return 'Quantité invalide';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: noteCtrl,
                decoration: InputDecoration(
                  labelText: 'Note (optionnel)',
                  filled: true,
                  fillColor: AppColors.secondaryFill,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await _livreurStockService.traiterDemande(
                  demande: demande,
                  quantiteServie: int.parse(qtyCtrl.text.trim()),
                  gestionnaireId: context.read<AppState>().userId,
                  noteGestionnaire: noteCtrl.text.trim().isEmpty
                      ? null
                      : noteCtrl.text.trim(),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) showSnackBar(context, 'Demande traitée');
              } catch (e, stack) {
                debugPrint('═══ traiterDemande ERROR ═══');
                debugPrint('Error: $e');
                debugPrint('Stack: $stack');
                if (mounted) {
                  showSnackBar(context, 'Erreur: $e', isError: true);
                }
              }
            },
            style: ElevatedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), elevation: 0),
            child: const Text('Valider'),
          ),
        ],
      ),
    );
  }

  void _showAttribuerStockInitialDialog(String partenaireId) {
    AppUser? selectedLivreur;
    ProduitCatalogue? selectedProduit;
    StockGestionnaire? selectedSourceAllocation; // admin only
    final qtyCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final isAdminUser = context.read<AppState>().userRole == UserRole.admin;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: const Text('Attribuer stock initial', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StreamBuilder<List<AppUser>>(
                    stream: UserService().getLivreursByPartenaire(partenaireId),
                    builder: (context, snapshot) {
                      final livreurs = snapshot.data ?? [];
                      return DropdownButtonFormField<String>(
                        value: selectedLivreur?.id,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Livreur',
                          filled: true,
                          fillColor: AppColors.secondaryFill,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                        ),
                        items: livreurs
                            .map(
                              (l) => DropdownMenuItem(
                                value: l.id,
                                child: Text(
                                  l.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          setDialogState(() {
                            selectedLivreur = livreurs
                                .where((l) => l.id == v)
                                .firstOrNull;
                          });
                        },
                        validator: (v) => v == null ? 'Livreur requis' : null,
                      );
                    },
                  ),
                  StreamBuilder<List<AppUser>>(
                    stream: UserService().getLivreursByPartenaire(partenaireId),
                    builder: (context, snapshot) {
                      final livreurs = snapshot.data ?? [];
                      if (livreurs.isNotEmpty) return const SizedBox.shrink();
                      return const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Aucun livreur disponible pour ce partenaire.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  StreamBuilder<List<ProduitCatalogue>>(
                    stream: _catalogueService.getProduitsPartenaire(partenaireId),
                    builder: (context, snapshot) {
                      final produits = snapshot.data ?? [];
                      return DropdownButtonFormField<String>(
                        value: selectedProduit?.id,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: 'Produit',
                          filled: true,
                          fillColor: AppColors.secondaryFill,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                        ),
                        items: produits
                            .map(
                              (p) => DropdownMenuItem(
                                value: p.id,
                                child: Text(
                                  '${p.nom} (stock: ${p.stockDisponible})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        selectedItemBuilder: (context) => produits
                            .map(
                              (p) => Text(
                                p.nom,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          setDialogState(() {
                            selectedProduit = null;
                            selectedSourceAllocation = null; // reset source
                            for (final p in produits) {
                              if (p.id == v) {
                                selectedProduit = p;
                                break;
                              }
                            }
                          });
                        },
                        validator: (v) => v == null ? 'Produit requis' : null,
                      );
                    },
                  ),
                  // Sélection du stock source (admin uniquement)
                  if (isAdminUser && selectedProduit != null) ...[
                    const SizedBox(height: 10),
                    StreamBuilder<List<StockGestionnaire>>(
                      stream: _stockGestionnaireService
                          .getStockPartenaire(partenaireId),
                      builder: (context, allocSnap) {
                        final allAllocs = allocSnap.data ?? const <StockGestionnaire>[];
                        final allocsForProduct = allAllocs
                            .where((a) =>
                                a.produitId == selectedProduit!.id &&
                                a.quantiteDisponible > 0)
                            .toList();
                        if (allocsForProduct.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text(
                              "Aucune allocation gestionnaire disponible pour ce produit. L'admin peut puiser directement dans l'entrepôt en laissant ce champ vide.",
                              style: TextStyle(color: Colors.grey, fontSize: 12),
                            ),
                          );
                        }
                        return StreamBuilder<List<AppUser>>(
                          stream: UserService()
                              .getUsersByRole(UserRole.gestionnaireStock),
                          builder: (context, userSnap) {
                            final nameById = <String, String>{
                              for (final u in (userSnap.data ?? const <AppUser>[]))
                                u.id: u.displayName,
                            };
                            // Reset si la sélection actuelle n'existe plus
                            if (selectedSourceAllocation != null &&
                                !allocsForProduct.any((a) =>
                                    a.id == selectedSourceAllocation!.id)) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                setDialogState(() => selectedSourceAllocation = null);
                              });
                            }
                            return DropdownButtonFormField<String>(
                              value: selectedSourceAllocation?.id,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: 'Puiser depuis le stock de',
                                filled: true,
                                fillColor: AppColors.secondaryFill,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                              ),
                              items: allocsForProduct
                                  .map((a) => DropdownMenuItem(
                                        value: a.id,
                                        child: Text(
                                          '${nameById[a.gestionnaireId] ?? a.gestionnaireId} — ${a.quantiteDisponible} dispo',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (v) {
                                setDialogState(() {
                                  selectedSourceAllocation = allocsForProduct
                                      .where((a) => a.id == v)
                                      .firstOrNull;
                                });
                              },
                              validator: (v) =>
                                  v == null ? 'Sélectionnez un stock source' : null,
                            );
                          },
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Quantité',
                      filled: true,
                      fillColor: AppColors.secondaryFill,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                    ),
                    validator: (v) {
                      final n = int.tryParse(v?.trim() ?? '');
                      if (n == null || n <= 0) return 'Quantité invalide';
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: noteCtrl,
                    decoration: InputDecoration(
                      labelText: 'Note (optionnel)',
                      filled: true,
                      fillColor: AppColors.secondaryFill,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                if (selectedLivreur == null || selectedProduit == null) {
                  showSnackBar(
                    context,
                    'Sélectionnez un livreur et un produit',
                    isError: true,
                  );
                  return;
                }
                try {
                  // L'admin choisit explicitement le stock gestionnaire à
                  // débiter ; les autres rôles utilisent leur propre allocation.
                  final sourceGestionnaireId = isAdminUser
                      ? (selectedSourceAllocation?.gestionnaireId ??
                          context.read<AppState>().userId)
                      : context.read<AppState>().userId;
                  await _livreurStockService.attribuerStockInitial(
                    partenaireId: partenaireId,
                    livreurId: selectedLivreur!.id,
                    livreurNom: selectedLivreur!.displayName,
                    produitId: selectedProduit!.id,
                    produitNom: selectedProduit!.nom,
                    quantite: int.parse(qtyCtrl.text.trim()),
                    gestionnaireId: sourceGestionnaireId,
                    note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    showSnackBar(context, 'Stock initial attribué');
                  }
                } catch (e) {
                  if (mounted) {
                    showSnackBar(context, 'Erreur: $e', isError: true);
                  }
                }
              },
              style: ElevatedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), elevation: 0),
              child: const Text('Attribuer'),
            ),
          ],
        ),
      ),
    );
  }

  // ── Dialogues (allocated stock) ──────────────────────────────────────────────

  void _showHistoriqueDialogAllocated(StockGestionnaire stock) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => Column(
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Historique — ${stock.produitNom}',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            const Divider(),
            Expanded(
              child: StreamBuilder<List<MouvementStock>>(
                stream: _stockService.getMouvementsParProduit(stock.produitId),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final mouvements = snap.data ?? [];
                  if (mouvements.isEmpty) {
                    return const Center(child: Text('Aucun mouvement'));
                  }
                  return ListView.builder(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: mouvements.length,
                    itemBuilder: (_, i) => _MouvementTile(mouvements[i]),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Responsive list helper ─────────────────────────────────────────────────

  Widget _buildDesktopList({
    required int itemCount,
    required IndexedWidgetBuilder itemBuilder,
    EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
  }) {
    final isWide = _isWide;
    if (isWide) {
      return ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 4),
        itemCount: itemCount,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: itemBuilder,
      );
    }
    return ListView.separated(
      padding: padding,
      itemCount: itemCount,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: itemBuilder,
    );
  }

  // ── Profil ─────────────────────────────────────────────────────────────────

  Widget _buildProfile() {
    final appState = context.watch<AppState>();
    final user = appState.currentUser;
    final isWide = _isWide;
    final content = ListView(
      key: const PageStorageKey('gest_profile'),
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
                user?.displayName ?? 'Gestionnaire',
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
              _infoRow(Icons.badge_outlined, 'Rôle', user?.role.name ?? 'gestionnaire_stock'),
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

// ── Widget Carte Commande ──────────────────────────────────────────────────────

class _CommandeCard extends StatelessWidget {
  final Commande commande;

  const _CommandeCard({required this.commande});

  @override
  Widget build(BuildContext context) {
    final hasIncident =
        commande.failureReason != null ||
        (commande.failureComment?.isNotEmpty ?? false) ||
        commande.scheduledRetryDate != null ||
        (commande.proofPhotoUrl?.isNotEmpty ?? false);
    final returnPending =
        commande.status == CommandeStatus.retournee &&
        commande.warehouseReturnReceivedAt == null;
    final returnConfirmed = commande.warehouseReturnReceivedAt != null;
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Container(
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
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CommandeDetailScreen(commande: commande),
            ),
          ),
        borderRadius: BorderRadius.circular(12),
        child: isWide
            ? _buildDesktopContent(hasIncident, returnPending, returnConfirmed)
            : _buildMobileContent(hasIncident, returnPending, returnConfirmed),
      ),
      ),
    );
  }

  Widget _buildDesktopContent(bool hasIncident, bool returnPending, bool returnConfirmed) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          ProductThumbnail(
            productId: commande.produitId,
            photoUrl: commande.produitPhotoUrl,
            size: 44,
            borderRadius: BorderRadius.circular(10),
          ),
          const SizedBox(width: 14),
          // Client + product + livreur
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  commande.client.name,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${commande.produitNom} × ${commande.quantity}',
                  style: const TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
                  overflow: TextOverflow.ellipsis,
                ),
                if (commande.closeuseNom != null && commande.closeuseNom!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person_outline, size: 13, color: AppColors.tertiaryLabel),
                        const SizedBox(width: 4),
                        Text(
                          commande.closeuseNom!,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.tertiaryLabel),
                        ),
                      ],
                    ),
                  ),
                if (commande.livreurId != null)
                  StreamBuilder<AppUser?>(
                    stream: UserService().streamUserByRole(commande.livreurId!, UserRole.livreur),
                    builder: (context, snapshot) {
                      final livreur = snapshot.data;
                      return Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.pedal_bike, size: 13, color: AppColors.tertiaryLabel),
                            const SizedBox(width: 4),
                            Text(
                              livreur?.displayName ?? 'Chargement...',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.tertiaryLabel),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Badges column
          if (commande.livreurId != null && (returnPending || returnConfirmed))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: returnConfirmed
                    ? AppColors.success.withValues(alpha: 0.08)
                    : AppColors.warning.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: returnConfirmed
                      ? AppColors.success.withValues(alpha: 0.3)
                      : AppColors.warning.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    returnConfirmed ? Icons.check_circle_outline : Icons.assignment_return_outlined,
                    size: 14,
                    color: returnConfirmed ? AppColors.success : AppColors.warning,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    returnConfirmed ? 'Retour reçu' : 'Retour à réceptionner',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: returnConfirmed ? AppColors.success : AppColors.warning,
                    ),
                  ),
                ],
              ),
            ),
          if (commande.livreurId != null && (returnPending || returnConfirmed))
            const SizedBox(width: 12),
          // Incident badge
          if (hasIncident)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.warning.withValues(alpha: 0.2)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.warning_amber_outlined, size: 14, color: AppColors.warning),
                  const SizedBox(width: 6),
                  Text(
                    commande.failureReason != null
                        ? 'Incident: ${commande.failureReason!.label}'
                        : 'Incident signalé',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.warning),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          if (hasIncident) const SizedBox(width: 12),
          // Status
          StatusBadge(status: commande.status),
          const SizedBox(width: 16),
          // Date
          Text(
            formatDate(commande.createdAt),
            style: const TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileContent(bool hasIncident, bool returnPending, bool returnConfirmed) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProductThumbnail(
                productId: commande.produitId,
                photoUrl: commande.produitPhotoUrl,
                size: 44,
                borderRadius: BorderRadius.circular(10),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      commande.client.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${commande.produitNom} × ${commande.quantity}',
                      style: const TextStyle(fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (commande.closeuseNom != null && commande.closeuseNom!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(Icons.person_outline, size: 12, color: AppColors.tertiaryLabel),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              commande.closeuseNom!,
                              style: const TextStyle(fontSize: 11, color: AppColors.tertiaryLabel),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(status: commande.status),
            ],
          ),
          const SizedBox(height: 4),
          if (commande.livreurId != null)
            StreamBuilder<AppUser?>(
              stream: UserService().streamUserByRole(
                commande.livreurId!,
                UserRole.livreur,
              ),
              builder: (context, snapshot) {
                final livreur = snapshot.data;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Livreur assigné: ${livreur?.displayName ?? 'Chargement...'}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.blueGrey.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Quantité à remettre: ${commande.quantity}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          if (commande.livreurId != null &&
              (returnPending || returnConfirmed))
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: returnConfirmed
                        ? AppColors.success.withValues(alpha: 0.08)
                        : AppColors.warning.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: returnConfirmed
                          ? AppColors.success.withValues(alpha: 0.3)
                          : AppColors.warning.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    returnConfirmed
                        ? 'Retour reçu à l\'entrepôt'
                        : 'Retour à réceptionner',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: returnConfirmed
                          ? AppColors.success
                          : AppColors.warning,
                    ),
                  ),
                ),
              ],
            ),
          if (commande.livreurId != null) const SizedBox(height: 8),
          if (hasIncident) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 4, bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (commande.failureReason != null)
                    Text(
                      'Motif: ${commande.failureReason!.label}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.warning,
                      ),
                    ),
                  if (commande.failureComment?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 4),
                    Text(
                      commande.failureComment!,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.warning,
                      ),
                    ),
                  ],
                  if (commande.scheduledRetryDate != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Reprogrammation: ${formatDate(commande.scheduledRetryDate!)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (commande.proofPhotoUrl?.isNotEmpty ?? false) ...[
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 72,
                            height: 72,
                            child: CachedNetworkImage(
                              imageUrl: commande.proofPhotoUrl!,
                              fit: BoxFit.cover,
                              placeholder: (_, imageUrl) => Container(
                                color: Colors.grey.shade200,
                                alignment: Alignment.center,
                                child: const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              errorWidget: (_, imageUrl, error) =>
                                  Container(
                                    color: Colors.grey.shade200,
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.broken_image_outlined,
                                    ),
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Preuve disponible. Touchez la carte pour voir le détail complet du retour.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          Text(
            formatDate(commande.createdAt),
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

// ── Widget Carte Stock Gestionnaire (alloué) ──────────────────────────────────

class _StockGestionnaireCard extends StatelessWidget {
  final StockGestionnaire stock;
  final VoidCallback onHistorique;
  /// Affiché uniquement pour l'admin : nom du gestionnaire qui détient
  /// cette allocation (permet de distinguer les allocations multiples
  /// d'un même produit pour un même partenaire).
  final String? gestionnaireNom;

  const _StockGestionnaireCard({
    required this.stock,
    required this.onHistorique,
    this.gestionnaireNom,
  });

  @override
  Widget build(BuildContext context) {
    final isLow = stock.isLowStock;
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: isLow
            ? Border.all(color: AppColors.error.withValues(alpha: 0.5), width: 1.5)
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onHistorique,
          child: isWide ? _buildDesktopContent(isLow) : _buildMobileContent(isLow),
        ),
      ),
    );
  }

  Widget _buildDesktopContent(bool isLow) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          // Product image
          ProductThumbnail(
            photoUrl: stock.produitPhotoUrl,
            size: 48,
            borderRadius: const BorderRadius.all(Radius.circular(10)),
          ),
          const SizedBox(width: 12),
          // Name
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  stock.produitNom,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
                if (gestionnaireNom != null && gestionnaireNom!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(Icons.person_outline, size: 12, color: AppColors.tertiaryLabel),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          gestionnaireNom!,
                          style: const TextStyle(fontSize: 11, color: AppColors.tertiaryLabel),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Badges
          if (isLow)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Alerte stock',
                style: TextStyle(fontSize: 11, color: AppColors.error, fontWeight: FontWeight.w600),
              ),
            ),
          if (isLow) const SizedBox(width: 8),
          // Stock chips
          _StockChip(
            label: 'Alloué',
            value: '${stock.quantiteAllouee}',
            color: AppColors.primary,
          ),
          const SizedBox(width: 8),
          _StockChip(
            label: 'Disponible',
            value: '${stock.quantiteDisponible}',
            color: isLow ? AppColors.error : AppColors.success,
          ),
          const SizedBox(width: 8),
          _StockChip(
            label: 'Sorti',
            value: '${stock.quantiteSortie}',
            color: AppColors.warning,
          ),
          const SizedBox(width: 16),
          // Action buttons
          OutlinedButton.icon(
            onPressed: onHistorique,
            icon: const Icon(Icons.history, size: 16),
            label: const Text('Historique'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileContent(bool isLow) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProductThumbnail(
                photoUrl: stock.produitPhotoUrl,
                size: 56,
                borderRadius: const BorderRadius.all(Radius.circular(12)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      stock.produitNom,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (gestionnaireNom != null && gestionnaireNom!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.person_outline, size: 12, color: AppColors.tertiaryLabel),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              gestionnaireNom!,
                              style: const TextStyle(fontSize: 11, color: AppColors.tertiaryLabel),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (isLow)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Alerte',
                    style: TextStyle(fontSize: 11, color: AppColors.error, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _StockChip(
                label: 'Alloué',
                value: '${stock.quantiteAllouee}',
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              _StockChip(
                label: 'Disponible',
                value: '${stock.quantiteDisponible}',
                color: isLow ? AppColors.error : AppColors.success,
              ),
              const SizedBox(width: 8),
              _StockChip(
                label: 'Sorti',
                value: '${stock.quantiteSortie}',
                color: AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: onHistorique,
                icon: const Icon(Icons.history, size: 16),
                label: const Text('Historique'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StockChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StockChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: RichText(
        text: TextSpan(
          style: DefaultTextStyle.of(context).style.copyWith(fontSize: 12),
          children: [
            TextSpan(
              text: '$value ',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: color,
                fontSize: 14,
              ),
            ),
            TextSpan(
              text: label,
              style: TextStyle(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Widget Ligne de Mouvement ──────────────────────────────────────────────────

class _MouvementTile extends StatelessWidget {
  final MouvementStock mouvement;

  const _MouvementTile(this.mouvement);

  IconData get _icon {
    switch (mouvement.type) {
      case TypeMouvementStock.entree:
        return Icons.arrow_downward;
      case TypeMouvementStock.sortie:
        return Icons.arrow_upward;
      case TypeMouvementStock.retour:
        return Icons.undo;
      case TypeMouvementStock.ajustement:
        return Icons.tune;
    }
  }

  Color get _color {
    switch (mouvement.type) {
      case TypeMouvementStock.entree:
        return Colors.green;
      case TypeMouvementStock.sortie:
        return Colors.orange;
      case TypeMouvementStock.retour:
        return Colors.blue;
      case TypeMouvementStock.ajustement:
        return Colors.purple;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: _color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(_icon, color: _color, size: 18),
      ),
      title: Text(
        mouvement.type.label,
        style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formatDate(mouvement.createdAt),
            style: const TextStyle(fontSize: 11),
          ),
          if (mouvement.note != null)
            Text(
              mouvement.note!,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
        ],
      ),
      trailing: Text(
        mouvement.type == TypeMouvementStock.ajustement
            ? '= ${mouvement.quantite}'
            : mouvement.type == TypeMouvementStock.sortie
            ? '−${mouvement.quantite}'
            : '+${mouvement.quantite}',
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: _color,
          fontSize: 14,
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem({required this.icon, required this.activeIcon, required this.label});
}

class _GestionnaireNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<_NavItem> items;

  const _GestionnaireNavBar({
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(items.length, (i) {
          final item = items[i];
          final isActive = i == currentIndex;
          return GestureDetector(
            onTap: () => onTap(i),
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              padding: EdgeInsets.symmetric(
                horizontal: isActive ? 14 : 8,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: isActive ? AppColors.primary.withValues(alpha: 0.1) : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isActive ? item.activeIcon : item.icon,
                    size: 22,
                    color: isActive ? AppColors.primary : AppColors.quaternaryLabel,
                  ),
                  if (isActive) ...[
                    const SizedBox(width: 6),
                    Text(
                      item.label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

enum _GestPeriodFilter {
  all,
  today,
  week;

  String get label {
    switch (this) {
      case _GestPeriodFilter.all:
        return 'Toutes';
      case _GestPeriodFilter.today:
        return "Aujourd'hui";
      case _GestPeriodFilter.week:
        return '7 derniers jours';
    }
  }
}
