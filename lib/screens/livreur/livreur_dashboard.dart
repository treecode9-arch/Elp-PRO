import 'dart:async';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/app_state.dart';
import '../../providers/commande_cache_provider.dart';
import '../../services/commande_service.dart';
import '../../services/livreur_stock_service.dart';
import '../../services/storage_service.dart';
import '../../services/partenaire_service.dart';
import '../../services/user_service.dart';
import '../../services/anti_fraude_service.dart';
import '../../models/commande.dart';
import '../../models/enums.dart';
import '../../models/partenaire.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/shimmer_loading.dart';
import '../../widgets/app_lifecycle_mixin.dart';
import '../../utils/helpers.dart';
import '../../config/app_constants.dart';
import '../shared/commande_detail_screen.dart';
import 'livreur_stock_tab.dart';
import 'navigation_screen.dart';
import 'livreur_profile_screen.dart';

class LivreurDashboard extends StatefulWidget {
  const LivreurDashboard({super.key});

  @override
  State<LivreurDashboard> createState() => _LivreurDashboardState();
}

class _LivreurDashboardState extends State<LivreurDashboard> with WidgetsBindingObserver, AppLifecycleRestorationMixin {
  final CommandeService _commandeService = CommandeService();
  final LivreurStockService _livreurStockService = LivreurStockService();
  final PartenaireService _partenaireService = PartenaireService();
  final UserService _userService = UserService();
  final AntiFraudeService _antiFraudeService = AntiFraudeService();
  static const double _livreurCommissionRate = 0.10;
  int _currentIndex = 0;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  CommandeStatus? _historyStatusFilter;
  _LivreurPeriodFilter _historyPeriodFilter = _LivreurPeriodFilter.all;
  DateTimeRange? _revenueDateRange;

  static const _navItems = [
    _NavItem(icon: Icons.inbox_outlined, activeIcon: Icons.inbox, label: 'Disponibles'),
    _NavItem(icon: Icons.two_wheeler_outlined, activeIcon: Icons.two_wheeler, label: 'En cours'),
    _NavItem(icon: Icons.history_outlined, activeIcon: Icons.history, label: 'Historique'),
    _NavItem(icon: Icons.account_balance_wallet_outlined, activeIcon: Icons.account_balance_wallet, label: 'Revenus'),
    _NavItem(icon: Icons.inventory_2_outlined, activeIcon: Icons.inventory_2, label: 'Stock'),
    _NavItem(icon: Icons.person_outline, activeIcon: Icons.person, label: 'Profil'),
  ];

  // ── State Restoration Methods ─────────────────────────────────────────────

  @override
  String get restorationKey => 'livreur';

  @override
  Future<Map<String, dynamic>> onSaveState() async {
    return {
      'tabIndex': _currentIndex,
      'searchQuery': _searchQuery,
      'historyStatusFilter': _historyStatusFilter?.name,
      'historyPeriodFilter': _historyPeriodFilter.name,
    };
  }

  @override
  Future<void> onRestoreState(Map<String, dynamic> state) async {
    setState(() {
      _currentIndex = state['tabIndex'] ?? 0;
      _searchQuery = state['searchQuery'] ?? '';
      _searchCtrl.text = _searchQuery;
      
      if (state['historyStatusFilter'] != null) {
        try {
          _historyStatusFilter = CommandeStatus.values.byName(state['historyStatusFilter']);
        } catch (e) {
          _historyStatusFilter = null;
        }
      }
      
      if (state['historyPeriodFilter'] != null) {
        try {
          _historyPeriodFilter = _LivreurPeriodFilter.values.byName(state['historyPeriodFilter']);
        } catch (e) {
          _historyPeriodFilter = _LivreurPeriodFilter.all;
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

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final user = appState.currentUser;
    final partenaires = appState.partenaireIds;
    final partenaireActif = appState.partenaireId;
    final isAvailable = user?.isAvailable ?? false;
    final isWide = _isWide;

    // Compute badge counts from cache
    final cache = context.watch<CommandeCacheProvider>();
    final availKey = CommandeCacheProvider.keyAvailablePartenaire(partenaireActif);
    final livreurKey = CommandeCacheProvider.keyLivreur(appState.userId);
    final availCount = cache.isReady(availKey)
        ? cache.get(availKey).length
        : 0;
    final myCommandes = cache.isReady(livreurKey) ? cache.get(livreurKey) : <Commande>[];
    final enCoursCount = myCommandes.where((c) =>
        c.status == CommandeStatus.priseEnCharge ||
        c.status == CommandeStatus.enCours ||
        c.status == CommandeStatus.enAttentePaiement ||
        c.status == CommandeStatus.tentativeEchouee).length;
    final historyCount = myCommandes.where((c) =>
        c.status == CommandeStatus.livree ||
        c.status == CommandeStatus.retournee ||
        c.status == CommandeStatus.annulee ||
        c.status == CommandeStatus.refusee).length;
    final badgeCounts = [availCount, enCoursCount, historyCount, 0, 0, 0];

    // Compute waiting end time for countdown in header
    DateTime? waitingEndTime;
    if (user?.debutAttente != null && user?.dureeAttenteMinutes != null) {
      final end = user!.debutAttente!.add(Duration(minutes: user.dureeAttenteMinutes!));
      if (end.isAfter(DateTime.now())) waitingEndTime = end;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Row(
          children: [
            if (isWide) _buildSideRail(isAvailable, partenaires, partenaireActif, appState, badgeCounts),
            Expanded(
              child: Column(
                children: [
                  if (!isWide) _buildMobileAppBar(isAvailable, partenaires, partenaireActif, appState, waitingEndTime),
                  if (isWide) _buildDesktopHeader(waitingEndTime),
                  Expanded(child: _buildCurrentTab(appState)),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: !isWide
          ? _LivreurNavBar(
              currentIndex: _currentIndex,
              onTap: (i) => _changeTab(i),
              items: _navItems,
              badgeCounts: badgeCounts,
            )
          : null,
    );
  }

  Widget _buildCurrentTab(AppState appState) {
    switch (_currentIndex) {
      case 0:
        return _buildAvailableTab();
      case 1:
        return _buildMyCommandesTab();
      case 2:
        return _buildHistoryTab();
      case 3:
        return _buildRevenueTab();
      case 4:
        return LivreurStockTab(
          livreurId: appState.userId,
          livreurNom: appState.currentUser?.displayName ?? '',
          partenaireId: appState.partenaireId,
        );
      case 5:
      default:
        return const LivreurProfileScreen();
    }
  }

  // ── Desktop sidebar rail ─────────────────────────────────────────────────

  Widget _buildSideRail(bool isAvailable, List<String> partenaires, String partenaireActif, AppState appState, List<int> badgeCounts) {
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
          const SizedBox(height: 20),
          // Availability toggle
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: GestureDetector(
              onTap: () => _toggleAvailability(!isAvailable),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: isAvailable ? AppColors.success.withValues(alpha: 0.08) : AppColors.secondaryFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isAvailable ? AppColors.success : AppColors.quaternaryLabel,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isAvailable ? 'Disponible' : 'Indisponible',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: isAvailable ? AppColors.success : AppColors.tertiaryLabel,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Nav items
          ...List.generate(_navItems.length, (i) {
            final item = _navItems[i];
            final selected = _currentIndex == i;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _changeTab(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary.withValues(alpha: 0.08) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(selected ? item.activeIcon : item.icon, size: 20, color: selected ? AppColors.primary : AppColors.tertiaryLabel),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                            color: selected ? AppColors.primary : AppColors.label,
                          ),
                        ),
                      ),
                      if (badgeCounts[i] > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: selected ? AppColors.primary : AppColors.tertiaryLabel,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${badgeCounts[i]}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white),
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
          if (partenaires.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: StreamBuilder<List<Partenaire>>(
                stream: _partenaireService.getActivePartenaires(),
                builder: (context, snapshot) {
                  final all = snapshot.data ?? const <Partenaire>[];
                  final nameById = {for (final p in all) p.id: p.name};
                  return _DesktopPartenaireDropdownWithCounts(
                    partenaires: partenaires,
                    partenaireActif: partenaireActif,
                    nameById: nameById,
                    commandeService: _commandeService,
                    onChanged: (id) { if (id != null) appState.setPartenaireActif(id); },
                  );
                },
              ),
            ),
          // Notifications
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.pushNamed(context, '/notifications'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: const Row(
                  children: [
                    Icon(Icons.notifications_outlined, size: 20, color: AppColors.tertiaryLabel),
                    SizedBox(width: 10),
                    Text('Notifications', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.label)),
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

  Widget _buildMobileAppBar(bool isAvailable, List<String> partenaires, String partenaireActif, AppState appState, DateTime? waitingEndTime) {
    return Container(
      color: Colors.white,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: [
              const Text(
                'Livreur',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.41),
              ),
              if (waitingEndTime != null) ...[
                const SizedBox(width: 10),
                _CountdownChip(
                  endTime: waitingEndTime,
                  onFinished: () { if (mounted) setState(() {}); },
                ),
              ],
              const Spacer(),
              // Availability pill toggle
              GestureDetector(
                onTap: () => _toggleAvailability(!isAvailable),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isAvailable
                        ? AppColors.success.withValues(alpha: 0.12)
                        : AppColors.secondaryFill,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isAvailable ? AppColors.success : AppColors.quaternaryLabel,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isAvailable ? 'Dispo' : 'Indispo',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: isAvailable ? AppColors.success : AppColors.tertiaryLabel,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.notifications_outlined, size: 22),
                onPressed: () => Navigator.pushNamed(context, '/notifications'),
              ),
              if (partenaires.length > 1)
                StreamBuilder<List<Partenaire>>(
                  stream: _partenaireService.getActivePartenaires(),
                  builder: (context, snapshot) {
                    final all = snapshot.data ?? const <Partenaire>[];
                    final nameById = {for (final p in all) p.id: p.name};
                    return _PartenairePopupWithCounts(
                      partenaires: partenaires,
                      partenaireActif: partenaireActif,
                      nameById: nameById,
                      commandeService: _commandeService,
                      onSelected: (id) => appState.setPartenaireActif(id),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Desktop header ───────────────────────────────────────────────────────

  Widget _buildDesktopHeader(DateTime? waitingEndTime) {
    final titles = ['Disponibles', 'En cours', 'Historique', 'Revenus', 'Stock', 'Profil'];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(32, 20, 32, 12),
      child: Row(
        children: [
          Text(
            titles[_currentIndex],
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.41),
          ),
          if (waitingEndTime != null) ...[
            const SizedBox(width: 16),
            _CountdownChip(
              endTime: waitingEndTime,
              onFinished: () { if (mounted) setState(() {}); },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAvailableTab() {
    final partenaireId = context.watch<AppState>().partenaireId;
    final isAvailable = context.watch<AppState>().currentUser?.isAvailable ?? false;
    final currentUser = context.watch<AppState>().currentUser;

    debugPrint(
      '[LivreurDashboard] _buildAvailableTab: partenaireId=$partenaireId',
    );

    if (partenaireId.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.business_outlined,
        title: 'Aucun partenaire assigné',
        subtitle:
            'Contactez l\'administrateur pour être assigné à un partenaire',
      );
    }

    if (!isAvailable) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: AppColors.secondaryFill,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Icon(
                  Icons.visibility_off_outlined,
                  size: 40,
                  color: AppColors.quaternaryLabel,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Vous êtes indisponible',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.41,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Activez votre disponibilité pour pouvoir prendre des commandes',
                style: TextStyle(
                  fontSize: 15,
                  color: AppColors.tertiaryLabel,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: 220,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () => _toggleAvailability(true),
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Activer la disponibilité'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Vérifier si le livreur est en période d'attente
    final enAttente = currentUser?.debutAttente != null && currentUser?.dureeAttenteMinutes != null;
    bool isWaiting = false;
    if (enAttente) {
      final finAttente = currentUser!.debutAttente!.add(Duration(minutes: currentUser.dureeAttenteMinutes!));
      isWaiting = finAttente.isAfter(DateTime.now());
    }

    return Column(
      children: [
        _buildSearchBar(),
        Expanded(
          child: Builder(
            builder: (context) {
              final cache = context.watch<CommandeCacheProvider>();
              final availKey = CommandeCacheProvider.keyAvailablePartenaire(partenaireId);
              cache.subscribeAvailableByPartenaire(partenaireId);

              if (!cache.isReady(availKey)) {
                return const CommandeListShimmer();
              }

              final commandes = _filterCommandes(cache.get(availKey));
              if (commandes.isEmpty && _searchQuery.isEmpty) {
                return const EmptyStateWidget(
                  icon: Icons.inbox_outlined,
                  title: 'Aucune commande disponible',
                  subtitle: 'Les nouvelles commandes apparaîtront ici en temps réel',
                );
              }

              return commandes.isEmpty
                  ? const EmptyStateWidget(
                      icon: Icons.search_off,
                      title: 'Aucun résultat',
                      subtitle: 'Essayez un autre terme de recherche',
                    )
                  : ListView.separated(
                      key: const PageStorageKey('liv_available'),
                      padding: EdgeInsets.only(top: 4, bottom: 80, left: _isWide ? 32 : 0, right: _isWide ? 32 : 0),
                      itemCount: commandes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final c = commandes[index];
                        return _AvailableCommandeCard(
                          commande: c,
                          onTake: () => _takeCommande(c),
                          isEnabled: isAvailable && !isWaiting,
                        );
                      },
                    );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMyCommandesTab() {
    final userId = context.read<AppState>().userId;
    final partenaireId = context.watch<AppState>().partenaireId;

    return Column(
      children: [
        _buildSearchBar(),
        Expanded(
          child: Builder(
            builder: (context) {
              final cache = context.watch<CommandeCacheProvider>();
              final livreurKey = CommandeCacheProvider.keyLivreur(userId);
              cache.subscribeByLivreur(userId);

              if (!cache.isReady(livreurKey)) {
                return const CommandeListShimmer();
              }

              final commandes = _filterCommandes(
                cache.get(livreurKey)
                    .where(
                      (c) =>
                          (c.status == CommandeStatus.priseEnCharge ||
                              c.status == CommandeStatus.enCours ||
                              c.status == CommandeStatus.enAttentePaiement ||
                              c.status == CommandeStatus.tentativeEchouee) &&
                          c.partenaireId == partenaireId,
                    )
                    .toList(),
              );

              if (commandes.isEmpty && _searchQuery.isEmpty) {
                return const EmptyStateWidget(
                  icon: Icons.delivery_dining,
                  title: 'Pas de commande en cours',
                );
              }

              return commandes.isEmpty
                  ? const EmptyStateWidget(
                      icon: Icons.search_off,
                      title: 'Aucun résultat',
                      subtitle: 'Essayez un autre terme de recherche',
                    )
                  : ListView.separated(
                      key: const PageStorageKey('liv_my_commandes'),
                      padding: EdgeInsets.only(top: 4, bottom: 80, left: _isWide ? 32 : 0, right: _isWide ? 32 : 0),
                      itemCount: commandes.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final c = commandes[index];
                        return _buildUnifiedCommandeCard(c, showActions: true);
                      },
                    );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    final userId = context.read<AppState>().userId;
    final partenaireId = context.watch<AppState>().partenaireId;
    final isWide = _isWide;
    final hasFilter = _historyStatusFilter != null || _historyPeriodFilter != _LivreurPeriodFilter.all;

    return Column(
      children: [
        // Barre de recherche + filtre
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
                      hintText: 'Rechercher client, produit, adresse...',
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
                      onPressed: () => _showHistoryFilterSheet(),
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
                if (_historyPeriodFilter != _LivreurPeriodFilter.all)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(_historyPeriodFilter.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                        const SizedBox(width: 4),
                        GestureDetector(onTap: () => setState(() => _historyPeriodFilter = _LivreurPeriodFilter.all), child: const Icon(Icons.close, size: 14, color: AppColors.primary)),
                      ]),
                    ),
                  ),
                if (_historyStatusFilter != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(_historyStatusFilter!.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                      const SizedBox(width: 4),
                      GestureDetector(onTap: () => setState(() => _historyStatusFilter = null), child: const Icon(Icons.close, size: 14, color: AppColors.primary)),
                    ]),
                  ),
              ],
            ),
          ),
        Expanded(
          child: Builder(
            builder: (context) {
              final cache = context.watch<CommandeCacheProvider>();
              final livreurKey = CommandeCacheProvider.keyLivreur(userId);
              cache.subscribeByLivreur(userId);

              if (!cache.isReady(livreurKey)) {
                return const CommandeListShimmer();
              }

              final all = cache.get(livreurKey)
                  .where(
                    (c) =>
                        (c.status == CommandeStatus.livree ||
                            c.status == CommandeStatus.retournee ||
                            c.status == CommandeStatus.tentativeEchouee) &&
                        c.partenaireId == partenaireId,
                  )
                  .toList();
              final commandes = _filterCommandes(all, applyHistoryFilters: true);

              // Commandes pending funds remittance (from ALL history, not filtered)
              final pendingRemittance = all.where((c) => _canLivreurRemitFunds(c)).toList();

              if (commandes.isEmpty && pendingRemittance.isEmpty && _searchQuery.isEmpty && !hasFilter) {
                return const EmptyStateWidget(
                  icon: Icons.history,
                  title: 'Aucun historique',
                );
              }

              if (commandes.isEmpty && pendingRemittance.isEmpty) {
                return const EmptyStateWidget(
                  icon: Icons.search_off,
                  title: 'Aucun résultat',
                  subtitle: 'Modifiez vos filtres ou votre recherche',
                );
              }

              return ListView.separated(
                key: const PageStorageKey('liv_history'),
                padding: EdgeInsets.only(top: 4, bottom: 80, left: isWide ? 32 : 0, right: isWide ? 32 : 0),
                itemCount: commandes.length + (pendingRemittance.isNotEmpty ? 1 : 0),
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  // First item: bulk remittance banner
                  if (pendingRemittance.isNotEmpty && index == 0) {
                    return _buildBulkRemittanceBanner(pendingRemittance);
                  }
                  final cIndex = pendingRemittance.isNotEmpty ? index - 1 : index;
                  final c = commandes[cIndex];
                  return _buildUnifiedCommandeCard(c, showActions: true);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  List<Commande> _filterRevenueCommandes(List<Commande> commandes) {
    if (_revenueDateRange == null) return commandes;
    final start = _revenueDateRange!.start;
    final end = _revenueDateRange!.end.add(const Duration(days: 1));
    return commandes.where((c) {
      final date = c.deliveredAt ?? c.createdAt;
      return !date.isBefore(start) && date.isBefore(end);
    }).toList();
  }

  void _setRevenueDatePreset(String key) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (key) {
      case 'today':
        setState(() => _revenueDateRange = DateTimeRange(start: today, end: today));
        break;
      case 'week':
        setState(() => _revenueDateRange = DateTimeRange(start: today.subtract(const Duration(days: 6)), end: today));
        break;
      case 'month':
        setState(() => _revenueDateRange = DateTimeRange(start: DateTime(now.year, now.month, 1), end: today));
        break;
    }
  }

  Future<void> _pickRevenueDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: now,
      initialDateRange: _revenueDateRange ?? DateTimeRange(start: now.subtract(const Duration(days: 7)), end: now),
      locale: const Locale('fr'),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            primary: AppColors.primary,
            onPrimary: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _revenueDateRange = picked);
    }
  }

  String get _revenueDateLabel {
    if (_revenueDateRange == null) return 'Toute la période';
    final s = formatDateShort(_revenueDateRange!.start);
    final e = formatDateShort(_revenueDateRange!.end);
    return s == e ? s : '$s → $e';
  }

  Widget _buildRevenueTab() {
    final userId = context.read<AppState>().userId;
    final partenaireId = context.watch<AppState>().partenaireId;
    final isWide = _isWide;
    final hasFilter = _revenueDateRange != null;

    final cache = context.watch<CommandeCacheProvider>();
    final livreurKey = CommandeCacheProvider.keyLivreur(userId);
    cache.subscribeByLivreur(userId);

    if (!cache.isReady(livreurKey)) {
      return const CommandeListShimmer(itemCount: 4);
    }

    return Builder(
      builder: (context) {
        final allLivrees = cache.get(livreurKey)
            .where((c) => c.status == CommandeStatus.livree && c.partenaireId == partenaireId)
            .toList();
        final livrees = _filterRevenueCommandes(allLivrees);

        double totalGains = 0;
        for (final c in livrees) {
          totalGains += _livreurNet(c.deliveryFee);
        }

        return SingleChildScrollView(
          key: const PageStorageKey('liv_revenue'),
          padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Raccourcis de période
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _revenueDateChip("Aujourd'hui", 'today'),
                    const SizedBox(width: 6),
                    _revenueDateChip('7 jours', 'week'),
                    const SizedBox(width: 6),
                    _revenueDateChip('Ce mois', 'month'),
                    const SizedBox(width: 6),
                    // Sélecteur de dates personnalisé
                    GestureDetector(
                      onTap: _pickRevenueDateRange,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.date_range, size: 14, color: AppColors.primary),
                            const SizedBox(width: 4),
                            Text('Choisir dates', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Période active + réinitialiser
              if (hasFilter)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_today, size: 12, color: AppColors.primary),
                            const SizedBox(width: 6),
                            Text(_revenueDateLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                          ],
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => setState(() => _revenueDateRange = null),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.refresh, size: 14, color: AppColors.error),
                              SizedBox(width: 4),
                              Text('Réinitialiser', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.error)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 16),

              // Total gains card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasFilter ? 'Gains nets · $_revenueDateLabel' : 'Gains nets · Total',
                      style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: -0.1),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatCurrency(totalGains),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.41,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${livrees.length} livraison${livrees.length > 1 ? 's' : ''} effectuée${livrees.length > 1 ? 's' : ''}',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 13,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'DÉTAIL DES LIVRAISONS',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.tertiaryLabel,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              if (livrees.isEmpty)
                EmptyStateWidget(
                  icon: Icons.attach_money,
                  title: hasFilter ? 'Aucune livraison sur cette période' : 'Aucune livraison',
                  subtitle: hasFilter
                      ? 'Essayez une autre période ou réinitialisez le filtre'
                      : 'Vos revenus apparaîtront ici après chaque livraison.',
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: List.generate(livrees.length, (i) {
                      final c = livrees[i];
                      final isLast = i == livrees.length - 1;
                      return Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: AppColors.success.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.check_circle_outline, size: 18, color: AppColors.success),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.client.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.41),
                                      ),
                                      Text(
                                        '${c.produitNom} · ${formatDate(c.deliveredAt ?? c.createdAt)}',
                                        style: const TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatCurrency(_livreurNet(c.deliveryFee)),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                    color: AppColors.primary,
                                    letterSpacing: -0.41,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!isLast)
                            const Padding(
                              padding: EdgeInsets.only(left: 60),
                              child: Divider(height: 0.5, thickness: 0.5),
                            ),
                        ],
                      );
                    }),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _revenueDateChip(String label, String key) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    bool isActive = false;
    if (_revenueDateRange != null) {
      switch (key) {
        case 'today':
          isActive = _revenueDateRange!.start == today && _revenueDateRange!.end == today;
          break;
        case 'week':
          isActive = _revenueDateRange!.start == today.subtract(const Duration(days: 6)) && _revenueDateRange!.end == today;
          break;
        case 'month':
          isActive = _revenueDateRange!.start == DateTime(now.year, now.month, 1) && _revenueDateRange!.end == today;
          break;
      }
    }
    return GestureDetector(
      onTap: () => _setRevenueDatePreset(key),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? AppColors.primary : AppColors.secondaryFill,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: isActive ? Colors.white : AppColors.secondaryLabel)),
      ),
    );
  }

  Future<void> _toggleAvailability(bool available) async {
    final userId = context.read<AppState>().userId;
    await _userService.toggleAvailability(userId, available);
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
            hintText: 'Rechercher client, produit, adresse...',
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

  List<Commande> _filterCommandes(List<Commande> commandes, {bool applyHistoryFilters = false}) {
    var result = commandes;
    if (applyHistoryFilters) {
      if (_historyPeriodFilter != _LivreurPeriodFilter.all) {
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        result = result.where((c) {
          switch (_historyPeriodFilter) {
            case _LivreurPeriodFilter.today:
              return c.createdAt.isAfter(today);
            case _LivreurPeriodFilter.week:
              return c.createdAt.isAfter(today.subtract(const Duration(days: 7)));
            case _LivreurPeriodFilter.all:
              return true;
          }
        }).toList();
      }
      if (_historyStatusFilter != null) {
        result = result.where((c) => c.status == _historyStatusFilter).toList();
      }
    }
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery;
      result = result.where((c) {
        return c.client.name.toLowerCase().contains(q) ||
            c.client.phone.toLowerCase().contains(q) ||
            c.client.address.toLowerCase().contains(q) ||
            c.produitNom.toLowerCase().contains(q);
      }).toList();
    }
    return result;
  }

  void _showHistoryFilterSheet() {
    CommandeStatus? tempStatus = _historyStatusFilter;
    _LivreurPeriodFilter tempPeriod = _historyPeriodFilter;
    final historyStatuses = [CommandeStatus.livree, CommandeStatus.retournee, CommandeStatus.tentativeEchouee];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.50,
          minChildSize: 0.30,
          maxChildSize: 0.85,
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
                      onPressed: () => setSheet(() { tempStatus = null; tempPeriod = _LivreurPeriodFilter.all; }),
                      child: const Text('Réinitialiser', style: TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('PÉRIODE', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5)),
                const SizedBox(height: 8),
                CupertinoSlidingSegmentedControl<_LivreurPeriodFilter>(
                  groupValue: tempPeriod,
                  onValueChanged: (v) => setSheet(() => tempPeriod = v ?? _LivreurPeriodFilter.all),
                  children: {
                    for (final p in _LivreurPeriodFilter.values)
                      p: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(p.label, style: const TextStyle(fontSize: 13))),
                  },
                ),
                const SizedBox(height: 20),
                const Text('STATUT', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8, runSpacing: 6,
                  children: [
                    _historyFilterChip('Tous', tempStatus == null, () => setSheet(() => tempStatus = null)),
                    ...historyStatuses.map(
                      (s) => _historyFilterChip(s.label, tempStatus == s, () => setSheet(() => tempStatus = s)),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity, height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() { _historyStatusFilter = tempStatus; _historyPeriodFilter = tempPeriod; });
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

  Widget _historyFilterChip(String label, bool selected, VoidCallback onTap) {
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

  Future<void> _takeCommande(Commande commande) async {
    final appState = context.read<AppState>();

    // Check availability
    if (appState.currentUser?.isAvailable != true) {
      showSnackBar(
        context,
        'Activez votre disponibilité d\'abord',
        isError: true,
      );
      return;
    }

    // Note: aucune limite sur le nombre de commandes simultanées.
    // Le rythme est régulé par le cycle anti-fraude (7 min / 30 min).
    final canTake = await _livreurStockService.canTakeCommande(
      livreurId: appState.userId,
      produitId: commande.produitId,
      quantite: commande.quantity,
    );
    if (!mounted) return;
    if (!canTake) {
      showSnackBar(
        context,
        'Stock insuffisant pour ${commande.produitNom} (demande: ${commande.quantity})',
        isError: true,
      );
      return;
    }

    final confirm = await showConfirmDialog(
      context,
      title: 'Prendre la commande ?',
      message:
          '${commande.client.name}\n${commande.client.address}\n${formatCurrency(commande.totalAmount)}',
    );

    if (confirm != true) return;
    if (!mounted) return;

    // ── Optimistic UI: instant feedback ──
    final cache = context.read<CommandeCacheProvider>();
    final partenaireId = appState.partenaireId;
    final availKey = CommandeCacheProvider.keyAvailablePartenaire(partenaireId);
    final livreurKey = CommandeCacheProvider.keyLivreur(appState.userId);

    // 1. Remove from "available" list instantly
    cache.optimisticRemove(availKey, commande.id);
    // 2. Add to "my commandes" list instantly with priseEnCharge status
    final optimisticCommande = commande.copyWith(
      status: CommandeStatus.priseEnCharge,
      livreurId: appState.userId,
      takenAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    cache.optimisticAdd(livreurKey, optimisticCommande);
    // 3. Switch tab immediately
    showSnackBar(context, 'Commande prise avec succès');
    setState(() => _currentIndex = 1);

    // ── Server call in background ──
    try {
      final success = await _commandeService.takeCommande(
        commande.id,
        appState.userId,
      );

      if (!mounted) return;
      if (success) {
        // Notify partenaire + closeuse (fire-and-forget)
        _commandeService.notifyCommandeTaken(
          commandeId: commande.id,
          commande: commande,
          livreurId: appState.userId,
        );
      } else {
        // Rollback optimistic update — Firestore listener will correct anyway
        showSnackBar(
          context,
          'Commande indisponible ou stock insuffisant',
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      showSnackBar(context, '$e', isError: true);
    }
  }

  double _livreurNet(double deliveryFee) =>
      deliveryFee * (1 - _livreurCommissionRate);

  double _platformRemittanceAmount(Commande commande) {
    final livreurShare = _livreurNet(commande.deliveryFee);
    final amount = commande.totalAmount - livreurShare;
    return amount < 0 ? 0 : amount;
  }

  bool _canLivreurRemitFunds(Commande c) {
    final paid = c.paymentStatus == PaymentStatus.payeEspeces ||
        c.paymentStatus == PaymentStatus.payeWave;
    return c.status == CommandeStatus.livree &&
        paid &&
        c.fundsRemittedToPlatformAt == null;
  }

  // ── Livreur card actions ─────────────────────────────────────────────

  Future<void> _markEnRoute(Commande commande) async {
    final userId = context.read<AppState>().userId;
    // Optimistic: update cache instantly
    context.read<CommandeCacheProvider>().optimisticUpdate(
      commande.id,
      (c) => c.copyWith(status: CommandeStatus.enCours, updatedAt: DateTime.now()),
    );
    showSnackBar(context, 'Commande en route');
    try {
      await _commandeService.updateStatus(
        commandeId: commande.id,
        newStatus: CommandeStatus.enCours,
        userId: userId,
      );
    } catch (e) {
      if (mounted) showSnackBar(context, '$e', isError: true);
    }
  }

  Future<void> _markAwaitingPaymentFromCard(Commande commande) async {
    final userId = context.read<AppState>().userId;
    // Optimistic: update cache instantly
    context.read<CommandeCacheProvider>().optimisticUpdate(
      commande.id,
      (c) => c.copyWith(status: CommandeStatus.enAttentePaiement, updatedAt: DateTime.now()),
    );
    showSnackBar(context, 'En attente de paiement');
    try {
      await _commandeService.markAsAwaitingPayment(
        commandeId: commande.id,
        userId: userId,
      );
    } catch (e) {
      if (mounted) showSnackBar(context, '$e', isError: true);
    }
  }

  void _retryDelivery(Commande commande) {
    _contactClientDialog(commande);
  }

  Future<void> _markDeliveredFromCard(Commande commande) async {
    final paymentStatus = await _showDeliveryPaymentDialog();
    if (paymentStatus == null) return;
    if (!mounted) return;

    final userId = context.read<AppState>().userId;
    // Optimistic: update cache instantly
    context.read<CommandeCacheProvider>().optimisticUpdate(
      commande.id,
      (c) => c.copyWith(
        status: CommandeStatus.livree,
        paymentStatus: paymentStatus,
        deliveredAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
    showSnackBar(context, 'Commande marquée livrée');
    try {
      await _commandeService.markAsDelivered(
        commandeId: commande.id,
        userId: userId,
        paymentStatus: paymentStatus,
        commande: commande,
      );
    } catch (e) {
      if (mounted) showSnackBar(context, '$e', isError: true);
    }
  }

  Future<PaymentStatus?> _showDeliveryPaymentDialog() {
    return showDialog<PaymentStatus?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mode de paiement'),
        content: const Text('Comment le client a-t-il réglé la commande ?'),
        actions: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, PaymentStatus.payeWave),
                icon: const Icon(Icons.waves, size: 16),
                label: const Text('Wave'),
              ),
              const SizedBox(height: 6),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(ctx, PaymentStatus.payeEspeces),
                icon: const Icon(Icons.payments, size: 16),
                label: const Text('Espèces'),
              ),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Annuler'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showFailureDialogFromCard(Commande commande) {
    FailureReason? selectedReason;
    final commentCtrl = TextEditingController();
    DateTime? scheduledRetryDate;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Signaler une non-livraison'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<FailureReason>(
                  decoration: const InputDecoration(labelText: 'Raison *'),
                  items: FailureReason.values
                      .where((r) =>
                          r != FailureReason.produitCasse &&
                          r != FailureReason.produitEndommage)
                      .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                      .toList(),
                  onChanged: (value) {
                    setDialogState(() {
                      selectedReason = value;
                      if (value == null ||
                          (value != FailureReason.clientIndisponible &&
                              value != FailureReason.reporte)) {
                        scheduledRetryDate = null;
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: commentCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Commentaire *',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (selectedReason != null &&
                    (selectedReason == FailureReason.clientIndisponible ||
                        selectedReason == FailureReason.reporte)) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final pickedDate = await showDatePicker(
                          context: ctx,
                          initialDate:
                              scheduledRetryDate ??
                              DateTime.now().add(const Duration(days: 1)),
                          firstDate: DateTime.now(),
                          lastDate:
                              DateTime.now().add(const Duration(days: 365)),
                          helpText: 'Date de reprogrammation',
                        );
                        if (pickedDate == null) return;
                        setDialogState(() {
                          scheduledRetryDate = DateTime(
                            pickedDate.year,
                            pickedDate.month,
                            pickedDate.day,
                            9,
                          );
                        });
                      },
                      icon: const Icon(Icons.event_repeat),
                      label: Text(
                        scheduledRetryDate == null
                            ? 'Ajouter une date de reprogrammation'
                            : 'Reprogrammée le ${formatDate(scheduledRetryDate!)}',
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Ajoutez cette date si le client a déjà confirmé une nouvelle livraison.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ],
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
                if (selectedReason == null || commentCtrl.text.trim().isEmpty) {
                  return;
                }
                if (selectedReason == FailureReason.reporte &&
                    scheduledRetryDate == null) {
                  return;
                }
                final userId = context.read<AppState>().userId;
                await _commandeService.markTentativeEchouee(
                  commandeId: commande.id,
                  userId: userId,
                  failureReason: selectedReason!,
                  commande: commande,
                  failureComment: commentCtrl.text.trim(),
                  scheduledRetryDate: scheduledRetryDate,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Confirmer'),
            ),
          ],
        ),
      ),
    );
  }

  // Raisons qui nécessitent l'intervention de l'admin (champs sensibles)
  static const _adminEscalationReasons = {
    'Mauvais produit dans le colis',
    'Quantité incorrecte',
    'Colis manquant au point de collecte',
    'Client conteste le montant',
    'Montant affiché incorrect',
    'Client refuse le colis (non conforme)',
    'Colis endommagé pendant le transport',
    'Colis endommagé constaté par le client',
    'Colis détérioré, retour nécessaire',
    'Prix affiché incorrect',
  };

  static List<String> _issueReasonsForStatus(CommandeStatus status) {
    switch (status) {
      case CommandeStatus.priseEnCharge:
        return const [
          'Adresse incorrecte ou incomplète',
          'Numéro de téléphone erroné',
          'Nom du client incorrect',
          'Mauvais produit dans le colis',
          'Quantité incorrecte',
          'Colis manquant au point de collecte',
          'Informations de zone erronées',
          'Autre',
        ];
      case CommandeStatus.enCours:
        return const [
          'Adresse introuvable sur place',
          'Client injoignable par téléphone',
          'Zone inaccessible ou dangereuse',
          'Colis endommagé pendant le transport',
          'Problème de véhicule',
          'Autre',
        ];
      case CommandeStatus.enAttentePaiement:
        return const [
          'Client conteste le montant',
          'Client veut changer le mode de paiement',
          'Client refuse le colis (non conforme)',
          'Colis endommagé constaté par le client',
          'Montant affiché incorrect',
          'Autre',
        ];
      case CommandeStatus.tentativeEchouee:
        return const [
          'Client toujours injoignable',
          'Adresse confirmée introuvable',
          'Client demande un report de date',
          'Colis détérioré, retour nécessaire',
          'Autre',
        ];
      default:
        return const ['Autre'];
    }
  }

  void _showReportIssueDialog(Commande commande) {
    String? selectedReason;
    final commentCtrl = TextEditingController();
    Uint8List? pickedImageBytes;
    bool isSubmitting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Signaler un problème'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Quel problème avez-vous constaté sur les informations de la commande ?',
                  style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
                ),
                const SizedBox(height: 14),
                ...List.generate(_issueReasonsForStatus(commande.status).length, (i) {
                  final reason = _issueReasonsForStatus(commande.status)[i];
                  final isSelected = selectedReason == reason;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setDialogState(() => selectedReason = reason),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected ? AppColors.warning.withValues(alpha: 0.1) : AppColors.secondaryFill,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected ? AppColors.warning : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                              size: 18,
                              color: isSelected ? AppColors.warning : AppColors.tertiaryLabel,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                reason,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                                  color: isSelected ? AppColors.warning : AppColors.label,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                if (selectedReason == 'Autre') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: commentCtrl,
                    maxLines: 3,
                    maxLength: 500,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'Décrivez le problème...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                // Image picker
                if (pickedImageBytes != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      pickedImageBytes!,
                      height: 120,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setDialogState(() => pickedImageBytes = null),
                      icon: const Icon(Icons.close, size: 16, color: AppColors.error),
                      label: const Text('Retirer', style: TextStyle(color: AppColors.error, fontSize: 12)),
                    ),
                  ),
                ] else
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picker = ImagePicker();
                      final file = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70, maxWidth: 1200);
                      if (file == null) return;
                      final bytes = await file.readAsBytes();
                      setDialogState(() => pickedImageBytes = bytes);
                    },
                    icon: const Icon(Icons.add_a_photo_outlined, size: 16),
                    label: const Text('Joindre une photo (optionnel)', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: (isSubmitting || selectedReason == null ||
                      (selectedReason == 'Autre' && commentCtrl.text.trim().isEmpty))
                  ? null
                  : () async {
                      setDialogState(() => isSubmitting = true);
                      final report = selectedReason == 'Autre'
                          ? commentCtrl.text.trim()
                          : selectedReason!;
                      final needsAdmin = _adminEscalationReasons.contains(selectedReason);
                      try {
                        String? imageUrl;
                        if (pickedImageBytes != null) {
                          imageUrl = await StorageService.uploadImage(
                            pickedImageBytes!,
                            fileName: 'issue_${commande.id}_${DateTime.now().millisecondsSinceEpoch}.jpg',
                          );
                        }
                        await _commandeService.reportIssue(
                          commandeId: commande.id,
                          userId: context.read<AppState>().userId,
                          issueReport: report,
                          issueImageUrl: imageUrl,
                          escalateToAdmin: needsAdmin,
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showSnackBar(context, 'Problème signalé avec succès');
                        }
                      } catch (e) {
                        setDialogState(() => isSubmitting = false);
                        if (mounted) showSnackBar(context, '$e', isError: true);
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warning,
                foregroundColor: Colors.white,
              ),
              child: isSubmitting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Signaler'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showReturnIssueDialogFromCard(Commande commande) async {
    FailureReason? selectedReason;
    final commentCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Signaler un problème colis'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<FailureReason>(
                decoration: const InputDecoration(labelText: 'Problème *'),
                items: FailureReason.values
                    .where((r) =>
                        r == FailureReason.produitCasse ||
                        r == FailureReason.produitEndommage)
                    .map((r) => DropdownMenuItem(value: r, child: Text(r.label)))
                    .toList(),
                onChanged: (value) => selectedReason = value,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description du problème *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Une photo de l\'état actuel du produit sera demandée avant validation.',
                style: Theme.of(ctx).textTheme.bodySmall,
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
              if (selectedReason == null || commentCtrl.text.trim().isEmpty) {
                return;
              }
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              await _reportReturnIssue(
                commande,
                reason: selectedReason!,
                comment: commentCtrl.text.trim(),
              );
            },
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
  }

  Future<void> _reportReturnIssue(
    Commande commande, {
    required FailureReason reason,
    required String comment,
  }) async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(
      source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (photo == null) return;
    if (!mounted) return;

    final bytes = await photo.readAsBytes();
    if (!mounted) return;

    final confirmed = await _showProofPreviewDialog(
      bytes,
      title: 'Confirmer la preuve du problème colis',
      message:
          'Cette photo sera enregistrée comme preuve de l\'état actuel du produit retourné.',
    );
    if (confirmed != true) return;
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Upload de la preuve du retour...'),
            ],
          ),
        ),
      ),
    );

    String? proofPhotoUrl;
    try {
      proofPhotoUrl = await StorageService.uploadImage(
        bytes,
        fileName:
            'return_issue_${commande.id}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) showSnackBar(context, 'Erreur upload photo: $e', isError: true);
      return;
    }

    if (!mounted) return;
    Navigator.pop(context);

    if (proofPhotoUrl == null) {
      showSnackBar(context, 'Échec de l\'upload. Réessayez.', isError: true);
      return;
    }

    final userId = context.read<AppState>().userId;
    await _commandeService.updateStatus(
      commandeId: commande.id,
      newStatus: CommandeStatus.retournee,
      userId: userId,
      failureReason: reason,
      failureComment: comment,
      proofPhotoUrl: proofPhotoUrl,
    );
  }

  Future<void> _markFundsRemittedFromCard(Commande commande) async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(
      source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (photo == null) return;
    if (!mounted) return;

    final bytes = await photo.readAsBytes();
    if (!mounted) return;

    final confirmed = await _showProofPreviewDialog(
      bytes,
      title: 'Confirmer la preuve de remise',
      message:
          'Cette photo sera enregistrée comme preuve de remise des fonds à la plateforme.',
    );
    if (confirmed != true) return;
    if (!mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Upload de la preuve de remise...'),
            ],
          ),
        ),
      ),
    );

    String? proofPhotoUrl;
    try {
      proofPhotoUrl = await StorageService.uploadImage(
        bytes,
        fileName:
            'remittance_${commande.id}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) showSnackBar(context, 'Erreur upload photo: $e', isError: true);
      return;
    }

    if (!mounted) return;
    Navigator.pop(context);

    if (proofPhotoUrl == null) {
      showSnackBar(context, 'Échec de l\'upload. Réessayez.', isError: true);
      return;
    }

    final userId = context.read<AppState>().userId;
    await _commandeService.markFundsRemittedToPlatform(
      commandeId: commande.id,
      userId: userId,
      proofPhotoUrl: proofPhotoUrl,
    );

    if (mounted) showSnackBar(context, 'Remise enregistrée avec succès');
  }

  Future<bool?> _showProofPreviewDialog(
    Uint8List bytes, {
    String title = 'Confirmer la photo',
    String message = 'Cette photo sera enregistrée comme preuve.',
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 250, maxWidth: 400),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(bytes, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Reprendre'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
  }

  Widget _buildUnifiedCommandeCard(Commande c, {bool showActions = false}) {
    final hasActions = showActions &&
        (c.status == CommandeStatus.priseEnCharge ||
            c.status == CommandeStatus.enCours ||
            c.status == CommandeStatus.enAttentePaiement ||
            c.status == CommandeStatus.tentativeEchouee);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Tappable info section ──
            InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CommandeDetailScreen(commande: c),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Product photo
                  SizedBox(
                    width: 100,
                    height: 110,
                    child: ProductPhoto(productId: c.produitId, photoUrl: c.produitPhotoUrl),
                  ),
                  // Info
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Client name + status badge
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.client.name,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -0.41,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              StatusBadge(status: c.status),
                            ],
                          ),
                          const SizedBox(height: 3),
                          // Phone
                          Row(
                            children: [
                              const Icon(Icons.phone_outlined, size: 12, color: AppColors.quaternaryLabel),
                              const SizedBox(width: 4),
                              Text(
                                c.client.phone,
                                style: const TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          // Product
                          Row(
                            children: [
                              const Icon(Icons.shopping_bag_outlined, size: 12, color: AppColors.quaternaryLabel),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  c.produitNom,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.label,
                                    letterSpacing: -0.2,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          if (c.closeuseNom != null && c.closeuseNom!.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                const Icon(Icons.person_outline, size: 12, color: AppColors.quaternaryLabel),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    c.closeuseNom!,
                                    style: const TextStyle(fontSize: 11, color: AppColors.tertiaryLabel),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 3),
                          // Address
                          Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 12, color: AppColors.quaternaryLabel),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  c.client.address,
                                  style: const TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Divider + Price/Payment row ──
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Divider(height: 1, color: AppColors.separator.withValues(alpha: 0.4)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatCurrency(c.totalAmount),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                          letterSpacing: -0.41,
                        ),
                      ),
                      const SizedBox(width: 8),
                      PaymentBadge(status: c.paymentStatus),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.access_time, size: 12, color: AppColors.quaternaryLabel),
                      const SizedBox(width: 3),
                      Text(
                        formatDate(c.createdAt),
                        style: const TextStyle(fontSize: 11, color: AppColors.quaternaryLabel),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Remittance summary (history tab, livree) ──
            if (c.status == CommandeStatus.livree &&
                (c.fundsRemittedToPlatformAt != null ||
                    (c.paymentStatus == PaymentStatus.payeEspeces ||
                        c.paymentStatus == PaymentStatus.payeWave))) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Divider(height: 1, color: AppColors.separator.withValues(alpha: 0.4)),
              ),
              _buildRemittanceInfo(c),
            ],

            // ── Action buttons ──
            if (hasActions) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Divider(height: 1, color: AppColors.separator.withValues(alpha: 0.4)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: _buildActionButtons(c),
              ),
            ],
          ],
        ),
      ),
        ),
      ),
    );
  }

  Widget _buildRemittanceInfo(Commande c) {
    final amountToRemit = _platformRemittanceAmount(c);
    final remittedAt = c.fundsRemittedToPlatformAt;
    final confirmedAt = c.platformFundsConfirmedAt;

    final color = confirmedAt != null
        ? AppColors.success
        : remittedAt != null
            ? AppColors.primary
            : AppColors.warning;
    final label = confirmedAt != null
        ? 'Fonds confirmés par la plateforme'
        : remittedAt != null
            ? 'Fonds remis, en attente de confirmation'
            : 'Montant à remettre à la plateforme';

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(Icons.account_balance_outlined, color: color, size: 14),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(color: color, fontWeight: FontWeight.w500, fontSize: 12),
                  ),
                  Text(
                    formatCurrency(amountToRemit),
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, letterSpacing: -0.41),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _contactClientDialog(Commande c) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Contacter le client'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(c.client.name, style: const TextStyle(fontWeight: FontWeight.w500)),
            const SizedBox(height: 12),
            SizedBox(
              height: 42,
              child: ElevatedButton.icon(
                onPressed: () => launchUrl(Uri.parse('tel:${c.client.phone}')),
                icon: const Icon(Icons.phone, size: 18),
                label: Text(c.client.phone),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            if (c.client.phoneSecondary != null && c.client.phoneSecondary!.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 42,
                child: OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse('tel:${c.client.phoneSecondary}')),
                  icon: const Icon(Icons.phone, size: 18),
                  label: Text(c.client.phoneSecondary!),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            const Text('Le client est-il disponible ?'),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Annuler', style: TextStyle(color: AppColors.tertiaryLabel)),
            ),
            SizedBox(
              height: 42,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _showIndisponibleDialog(c);
                },
                icon: Icon(Icons.close, size: 18, color: AppColors.error),
                label: Text('Indisponible', style: TextStyle(color: AppColors.error)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppColors.error.withValues(alpha: 0.5)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 42,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _markEnRoute(c);
                },
                icon: const Icon(Icons.people, size: 18),
                label: const Text('Disponible'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showIndisponibleDialog(Commande commande) {
    FailureReason? selectedReason;
    final commentCtrl = TextEditingController();

    final raisonsRelance = {
      FailureReason.decrochePas,
      FailureReason.injoignable,
      FailureReason.clientIndisponible,
      FailureReason.reporte,
    };

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isRelance = selectedReason != null && raisonsRelance.contains(selectedReason);
          final message = isRelance
              ? 'La commande restera dans vos échouées. Vous pourrez la relancer quand le client sera disponible. Votre place sera libérée pour prendre d\'autres commandes.'
              : 'La commande sera remise en attente pour qu\'un autre livreur puisse la prendre.';
          final buttonLabel = isRelance ? 'Marquer échouée' : 'Libérer la commande';

          return AlertDialog(
            title: const Text('Client indisponible'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message, style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel)),
                  const SizedBox(height: 14),
                  const Text('Raison', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  const SizedBox(height: 6),
                  ...FailureReason.values.map((reason) => RadioListTile<FailureReason>(
                    title: Text(reason.label, style: const TextStyle(fontSize: 14)),
                    value: reason,
                    groupValue: selectedReason,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setDialogState(() => selectedReason = v),
                  )),
                  const SizedBox(height: 8),
                  TextField(
                    controller: commentCtrl,
                    maxLines: 2,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      hintText: 'Commentaire (optionnel)',
                      border: OutlineInputBorder(),
                      isDense: true,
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
                onPressed: selectedReason == null
                    ? null
                    : () async {
                        final userId = context.read<AppState>().userId;
                        try {
                          if (isRelance) {
                            await _commandeService.markTentativeEchouee(
                              commandeId: commande.id,
                              userId: userId,
                              failureReason: selectedReason!,
                              commande: commande,
                              failureComment: commentCtrl.text.trim().isNotEmpty
                                  ? commentCtrl.text.trim()
                                  : null,
                            );
                          } else {
                            await _commandeService.updateStatus(
                              commandeId: commande.id,
                              newStatus: CommandeStatus.enAttente,
                              userId: userId,
                              failureReason: selectedReason,
                              failureComment: commentCtrl.text.trim().isNotEmpty
                                  ? commentCtrl.text.trim()
                                  : null,
                            );
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            showSnackBar(
                              context,
                              isRelance
                                  ? 'Commande en échec — relancez-la dans l\'onglet "En cours"'
                                  : 'Commande libérée',
                            );
                          }
                        } catch (e) {
                          if (mounted) showSnackBar(context, '$e', isError: true);
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: selectedReason != null && isRelance
                      ? AppColors.warning
                      : AppColors.error,
                  foregroundColor: Colors.white,
                ),
                child: Text(buttonLabel),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBulkRemittanceBanner(List<Commande> pendingCommandes) {
    final totalToRemit = pendingCommandes.fold<double>(
        0, (sum, c) => sum + _platformRemittanceAmount(c));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.primary,
              AppColors.primary.withValues(alpha: 0.85),
            ],
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.account_balance, size: 20, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Fonds à remettre',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.41,
                        ),
                      ),
                      Text(
                        '${pendingCommandes.length} commande${pendingCommandes.length > 1 ? 's' : ''} en attente',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  formatCurrency(totalToRemit),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.41,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton.icon(
                onPressed: () => _markBulkFundsRemitted(pendingCommandes),
                icon: const Icon(Icons.receipt_long, size: 18),
                label: Text(
                  'Remettre les fonds (${pendingCommandes.length} commande${pendingCommandes.length > 1 ? 's' : ''})',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _markBulkFundsRemitted(List<Commande> commandes) async {
    final totalToRemit = commandes.fold<double>(
        0, (sum, c) => sum + _platformRemittanceAmount(c));

    // Show confirmation bottom sheet with summary
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.85,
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
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Text(
                  'Remise groupée des fonds',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.41,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${commandes.length} commande${commandes.length > 1 ? 's' : ''} · Total: ${formatCurrency(totalToRemit)}',
                  style: const TextStyle(fontSize: 14, color: AppColors.tertiaryLabel),
                ),
                const SizedBox(height: 16),

                // List of commandes
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: List.generate(commandes.length, (i) {
                      final c = commandes[i];
                      final amount = _platformRemittanceAmount(c);
                      final isLast = i == commandes.length - 1;
                      return Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: AppColors.warning.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.receipt_outlined, size: 16, color: AppColors.warning),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.client.name,
                                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: -0.2),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        '${c.produitNom} · ${formatDate(c.deliveredAt ?? c.createdAt)}',
                                        style: const TextStyle(fontSize: 11, color: AppColors.tertiaryLabel),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatCurrency(amount),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                    color: AppColors.primary,
                                    letterSpacing: -0.41,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (!isLast)
                            const Padding(
                              padding: EdgeInsets.only(left: 56),
                              child: Divider(height: 0.5, thickness: 0.5),
                            ),
                        ],
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 16),

                // Total
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total à remettre',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.41,
                        ),
                      ),
                      Text(
                        formatCurrency(totalToRemit),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                          letterSpacing: -0.41,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.camera_alt, size: 18),
                    label: const Text(
                      'Prendre la photo preuve',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.41),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (confirmed != true || !mounted) return;

    // Pick proof photo
    final picker = ImagePicker();
    final photo = await picker.pickImage(
      source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (photo == null || !mounted) return;

    final bytes = await photo.readAsBytes();
    if (!mounted) return;

    final photoConfirmed = await _showProofPreviewDialog(
      bytes,
      title: 'Confirmer la preuve de remise groupée',
      message:
          'Cette photo sera enregistrée comme preuve de remise des fonds pour ${commandes.length} commande${commandes.length > 1 ? 's' : ''}.',
    );
    if (photoConfirmed != true || !mounted) return;

    // Upload
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 16),
              Text('Upload de la preuve de remise...'),
            ],
          ),
        ),
      ),
    );

    String? proofPhotoUrl;
    try {
      proofPhotoUrl = await StorageService.uploadImage(
        bytes,
        fileName:
            'bulk_remittance_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) showSnackBar(context, 'Erreur upload photo: $e', isError: true);
      return;
    }

    if (!mounted) return;
    Navigator.pop(context);

    if (proofPhotoUrl == null) {
      showSnackBar(context, 'Échec de l\'upload. Réessayez.', isError: true);
      return;
    }

    // Mark all as remitted
    final userId = context.read<AppState>().userId;
    try {
      await _commandeService.markBulkFundsRemittedToPlatform(
        commandeIds: commandes.map((c) => c.id).toList(),
        userId: userId,
        proofPhotoUrl: proofPhotoUrl,
      );
      if (mounted) {
        showSnackBar(
          context,
          'Remise enregistrée pour ${commandes.length} commande${commandes.length > 1 ? 's' : ''}',
        );
      }
    } catch (e) {
      if (mounted) showSnackBar(context, 'Erreur: $e', isError: true);
    }
  }

  Widget _buildActionButtons(Commande c) {
    // Bloquer les actions si un problème est en cours de résolution
    if (c.hasIssue) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.warning.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.hourglass_top_rounded, size: 18, color: AppColors.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                c.issueEscalatedToAdmin
                    ? 'En attente de correction par l\'admin...'
                    : 'En attente de correction par la closeuse...',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.warning),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (c.status == CommandeStatus.tentativeEchouee) ...[
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: () => _retryDelivery(c),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Relancer la livraison'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
        if (c.status == CommandeStatus.priseEnCharge) ...[
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: () => _contactClientDialog(c),
              icon: const Icon(Icons.phone_in_talk, size: 18),
              label: const Text('Contacter le client'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.enCours,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
        if (c.status == CommandeStatus.enCours) ...[
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: () => _markAwaitingPaymentFromCard(c),
              icon: const Icon(Icons.place, size: 18),
              label: const Text('Arrivé chez le client'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.enAttentePaiementStatus,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
        if (c.status == CommandeStatus.enAttentePaiement) ...[
          SizedBox(
            width: double.infinity,
            height: 42,
            child: ElevatedButton.icon(
              onPressed: () => _markDeliveredFromCard(c),
              icon: const Icon(Icons.payments, size: 18),
              label: const Text('Paiement reçu'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.livree,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            height: 38,
            child: OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse('tel:${c.client.phone}')),
              icon: Icon(Icons.phone, size: 15, color: AppColors.success),
              label: Text('Appeler le client', style: TextStyle(color: AppColors.success, fontSize: 12)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.success.withValues(alpha: 0.5)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
            ),
          ),
        ],
        // Signaler un problème — tous les statuts actifs (avant livraison terminée)
        if (c.status == CommandeStatus.priseEnCharge ||
            c.status == CommandeStatus.enCours ||
            c.status == CommandeStatus.enAttentePaiement ||
            c.status == CommandeStatus.tentativeEchouee) ...[
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            height: 38,
            child: OutlinedButton.icon(
              onPressed: () => _showReportIssueDialog(c),
              icon: const Icon(Icons.report_problem_outlined, size: 15, color: AppColors.warning),
              label: const Text('Signaler un problème', style: TextStyle(color: AppColors.warning, fontSize: 12)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.warning.withValues(alpha: 0.5)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _AvailableCommandeCard extends StatelessWidget {
  final Commande commande;
  final VoidCallback onTake;
  final bool isEnabled;

  const _AvailableCommandeCard({
    required this.commande,
    required this.onTake,
    this.isEnabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: AbsorbPointer(
        absorbing: !isEnabled,
        child: Opacity(
          opacity: isEnabled ? 1.0 : 0.5,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTake,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              clipBehavior: Clip.antiAlias,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 100,
                      child: ProductPhoto(
                        productId: commande.produitId,
                        photoUrl: commande.produitPhotoUrl,
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              commande.client.name,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                letterSpacing: -0.41,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on_outlined,
                                  size: 13,
                                  color: AppColors.tertiaryLabel,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    commande.client.address,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.tertiaryLabel,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Icon(
                                  Icons.shopping_bag_outlined,
                                  size: 13,
                                  color: AppColors.tertiaryLabel,
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    commande.produitNom,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.tertiaryLabel,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            if (commande.closeuseNom != null &&
                                commande.closeuseNom!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Icon(
                                    Icons.person_outline,
                                    size: 13,
                                    color: AppColors.tertiaryLabel,
                                  ),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      commande.closeuseNom!,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.tertiaryLabel,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Text(
                                  formatCurrency(commande.totalAmount),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primary,
                                    letterSpacing: -0.41,
                                  ),
                                ),
                                const Spacer(),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isEnabled
                                        ? AppColors.success
                                        : AppColors.quaternaryLabel,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Prendre',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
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

class _LivreurNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<_NavItem> items;
  final List<int> badgeCounts;

  const _LivreurNavBar({
    required this.currentIndex,
    required this.onTap,
    required this.items,
    required this.badgeCounts,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(items.length, (i) {
          final item = items[i];
          final isSelected = i == currentIndex;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTap(i),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeInOut,
                    padding: EdgeInsets.symmetric(
                      horizontal: isSelected ? 14 : 0,
                      vertical: isSelected ? 4 : 4,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary.withValues(alpha: 0.1)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Badge(
                      isLabelVisible: badgeCounts[i] > 0,
                      label: Text(
                        '${badgeCounts[i]}',
                        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: Colors.white),
                      ),
                      child: Icon(
                        isSelected ? item.activeIcon : item.icon,
                        size: 24,
                        color: isSelected ? AppColors.primary : AppColors.quaternaryLabel,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeInOut,
                    alignment: Alignment.topCenter,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: isSelected ? 1.0 : 0.0,
                      child: isSelected
                          ? Text(
                              item.label,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                                letterSpacing: -0.1,
                              ),
                            )
                          : const SizedBox(height: 14),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ── Available count badge ──────────────────────────────────────────────────

class _AvailableCountBadge extends StatelessWidget {
  final int count;
  final bool small;

  const _AvailableCountBadge({required this.count, this.small = false});

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final size = small ? 18.0 : 20.0;
    final fontSize = small ? 10.0 : 11.0;
    return Container(
      constraints: BoxConstraints(minWidth: size, minHeight: size),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(size / 2),
      ),
      child: Center(
        child: Text(
          count > 99 ? '99+' : '$count',
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

// ── Mobile partner popup with available counts ─────────────────────────────

class _PartenairePopupWithCounts extends StatelessWidget {
  final List<String> partenaires;
  final String partenaireActif;
  final Map<String, String> nameById;
  final CommandeService commandeService;
  final ValueChanged<String> onSelected;

  const _PartenairePopupWithCounts({
    required this.partenaires,
    required this.partenaireActif,
    required this.nameById,
    required this.commandeService,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    // Show badge on icon for current partner's available count
    return StreamBuilder<List<Commande>>(
      stream: commandeService.getAvailableCommandesByPartenaire(partenaireActif),
      builder: (context, activeSnap) {
        final activeCount = activeSnap.data?.length ?? 0;
        return PopupMenuButton<String>(
          tooltip: 'Changer de partenaire',
          onSelected: onSelected,
          icon: Badge(
            isLabelVisible: activeCount > 0,
            label: Text(
              activeCount > 99 ? '99+' : '$activeCount',
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
            ),
            backgroundColor: AppColors.primary,
            child: const Icon(Icons.business, size: 22),
          ),
          itemBuilder: (_) => partenaires
              .map((id) => PopupMenuItem<String>(
                    value: id,
                    child: _PartenaireMenuItemWithCount(
                      partenaireId: id,
                      name: nameById[id] ?? id,
                      isActive: id == partenaireActif,
                      commandeService: commandeService,
                    ),
                  ))
              .toList(),
        );
      },
    );
  }
}

class _PartenaireMenuItemWithCount extends StatelessWidget {
  final String partenaireId;
  final String name;
  final bool isActive;
  final CommandeService commandeService;

  const _PartenaireMenuItemWithCount({
    required this.partenaireId,
    required this.name,
    required this.isActive,
    required this.commandeService,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Commande>>(
      stream: commandeService.getAvailableCommandesByPartenaire(partenaireId),
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        return Row(
          children: [
            if (isActive)
              const Padding(
                padding: EdgeInsets.only(right: 6),
                child: Icon(Icons.check, size: 16, color: AppColors.primary),
              ),
            Expanded(
              child: Text(name, overflow: TextOverflow.ellipsis),
            ),
            if (count > 0) ...[
              const SizedBox(width: 8),
              _AvailableCountBadge(count: count, small: true),
            ],
          ],
        );
      },
    );
  }
}

// ── Desktop sidebar partner dropdown with available counts ─────────────────

class _DesktopPartenaireDropdownWithCounts extends StatelessWidget {
  final List<String> partenaires;
  final String partenaireActif;
  final Map<String, String> nameById;
  final CommandeService commandeService;
  final ValueChanged<String?> onChanged;

  const _DesktopPartenaireDropdownWithCounts({
    required this.partenaires,
    required this.partenaireActif,
    required this.nameById,
    required this.commandeService,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Current partner available count summary
          StreamBuilder<List<Commande>>(
            stream: commandeService.getAvailableCommandesByPartenaire(partenaireActif),
            builder: (context, snapshot) {
              final count = snapshot.data?.length ?? 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 14,
                      color: count > 0 ? AppColors.primary : AppColors.quaternaryLabel,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$count disponible${count > 1 ? 's' : ''}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: count > 0 ? AppColors.primary : AppColors.quaternaryLabel,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          DropdownButton<String>(
            value: partenaires.contains(partenaireActif) ? partenaireActif : null,
            isExpanded: true,
            underline: const SizedBox.shrink(),
            icon: const Icon(Icons.swap_horiz, size: 18, color: AppColors.tertiaryLabel),
            items: partenaires
                .map((id) => DropdownMenuItem(
                      value: id,
                      child: _DropdownPartenaireItemWithCount(
                        partenaireId: id,
                        name: nameById[id] ?? id,
                        commandeService: commandeService,
                      ),
                    ))
                .toList(),
            onChanged: (id) {
              if (id != null) onChanged(id);
            },
          ),
        ],
      ),
    );
  }
}

class _DropdownPartenaireItemWithCount extends StatelessWidget {
  final String partenaireId;
  final String name;
  final CommandeService commandeService;

  const _DropdownPartenaireItemWithCount({
    required this.partenaireId,
    required this.name,
    required this.commandeService,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Commande>>(
      stream: commandeService.getAvailableCommandesByPartenaire(partenaireId),
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        return Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: const TextStyle(fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (count > 0) ...[
              const SizedBox(width: 6),
              _AvailableCountBadge(count: count, small: true),
            ],
          ],
        );
      },
    );
  }
}

enum _LivreurPeriodFilter {
  all,
  today,
  week;

  String get label {
    switch (this) {
      case _LivreurPeriodFilter.all:
        return 'Toutes';
      case _LivreurPeriodFilter.today:
        return "Aujourd'hui";
      case _LivreurPeriodFilter.week:
        return '7 derniers jours';
    }
  }
}

class _CountdownChip extends StatefulWidget {
  final DateTime endTime;
  final VoidCallback? onFinished;

  const _CountdownChip({required this.endTime, this.onFinished});

  @override
  State<_CountdownChip> createState() => _CountdownChipState();
}

class _CountdownChipState extends State<_CountdownChip> {
  late Timer _timer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _updateRemaining();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateRemaining();
    });
  }

  void _updateRemaining() {
    final now = DateTime.now();
    final diff = widget.endTime.difference(now);
    if (diff.isNegative || diff == Duration.zero) {
      setState(() => _remaining = Duration.zero);
      _timer.cancel();
      widget.onFinished?.call();
    } else {
      setState(() => _remaining = diff);
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_remaining == Duration.zero) return const SizedBox.shrink();

    final minutes = _remaining.inMinutes;
    final seconds = _remaining.inSeconds % 60;
    final timeStr = '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.timer_outlined, size: 16, color: AppColors.warning),
          const SizedBox(width: 5),
          Text(
            timeStr,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
              color: AppColors.warning,
            ),
          ),
        ],
      ),
    );
  }
}
