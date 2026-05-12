import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../providers/commande_cache_provider.dart';
import '../../services/commande_service.dart';
import '../../services/catalogue_service.dart';
import '../../services/user_service.dart';
import '../../services/partenaire_service.dart';
import '../../models/commande.dart';
import '../../models/user.dart';
import '../../models/partenaire.dart';
import '../../models/enums.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/shimmer_loading.dart';
import '../../widgets/animated_nav_bar.dart';
import '../../widgets/app_lifecycle_mixin.dart';
import '../../utils/helpers.dart';
import '../../config/app_constants.dart';
import 'create_user_screen.dart';
import 'manage_users_screen.dart';
import 'manage_zones_screen.dart';
import 'catalogue_admin_screen.dart';
import 'multi_partner_assignments_screen.dart';
import '../shared/commande_detail_screen.dart';
import '../shared/edit_commande_screen.dart';
import '../shared/finances_screen.dart';
import '../shared/stats_screen.dart';
import '../shared/activity_log_screen.dart';
import '../gestionnaire_stock/gestionnaire_stock_dashboard.dart';
import 'admin_create_commande_mixin.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard>
    with AdminCreateCommandeMixin, WidgetsBindingObserver, AppLifecycleRestorationMixin {
  final CommandeService _commandeService = CommandeService();
  final CatalogueService _catalogueService = CatalogueService();
  final UserService _userService = UserService();
  final PartenaireService _partenaireService = PartenaireService();

  @override
  CommandeService get commandeService => _commandeService;
  @override
  CatalogueService get catalogueService => _catalogueService;
  @override
  PartenaireService get partenaireService => _partenaireService;
  int _currentIndex = 0;
  bool _isSearching = false;
  String _searchQuery = '';
  UserRole? _filterRole;
  final TextEditingController _searchCtrl = TextEditingController();
  bool _commandeSearching = false;
  String _commandeSearchQuery = '';
  final TextEditingController _commandeSearchCtrl = TextEditingController();
  String? _selectedPartenaireId;
  CommandeStatus? _commandeStatusFilter;
  _AdminPeriodFilter _commandePeriodFilter = _AdminPeriodFilter.all;

  String get _currentTitle {
    switch (_currentIndex) {
      case 0:
        return 'Dashboard';
      case 1:
        return 'Commandes';
      case 2:
        return 'Utilisateurs';
      case 3:
        return 'Plus';
      default:
        return 'Dashboard';
    }
  }

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  static const _navItems = [
    _NavItem(icon: Icons.dashboard_outlined, activeIcon: Icons.dashboard, label: 'Dashboard'),
    _NavItem(icon: Icons.list_alt_outlined, activeIcon: Icons.list_alt, label: 'Commandes'),
    _NavItem(icon: Icons.people_outlined, activeIcon: Icons.people, label: 'Utilisateurs'),
    _NavItem(icon: Icons.settings_outlined, activeIcon: Icons.settings, label: 'Plus'),
  ];

  // ── State Restoration Methods ─────────────────────────────────────────────

  @override
  String get restorationKey => 'admin';

  @override
  Future<Map<String, dynamic>> onSaveState() async {
    return {
      'tabIndex': _currentIndex,
      'searchQuery': _searchQuery,
      'commandeSearchQuery': _commandeSearchQuery,
      'selectedPartenaireId': _selectedPartenaireId,
      'commandeStatusFilter': _commandeStatusFilter?.name,
      'commandePeriodFilter': _commandePeriodFilter.name,
      'filterRole': _filterRole?.name,
    };
  }

  @override
  Future<void> onRestoreState(Map<String, dynamic> state) async {
    setState(() {
      _currentIndex = state['tabIndex'] ?? 0;
      _searchQuery = state['searchQuery'] ?? '';
      _commandeSearchQuery = state['commandeSearchQuery'] ?? '';
      _selectedPartenaireId = state['selectedPartenaireId'];
      
      if (state['commandeStatusFilter'] != null) {
        try {
          _commandeStatusFilter = CommandeStatus.values.byName(state['commandeStatusFilter']);
        } catch (e) {
          _commandeStatusFilter = null;
        }
      }
      
      if (state['commandePeriodFilter'] != null) {
        try {
          _commandePeriodFilter = _AdminPeriodFilter.values.byName(state['commandePeriodFilter']);
        } catch (e) {
          _commandePeriodFilter = _AdminPeriodFilter.all;
        }
      }
      
      if (state['filterRole'] != null) {
        try {
          _filterRole = UserRole.values.byName(state['filterRole']);
        } catch (e) {
          _filterRole = null;
        }
      }
      
      // Restore search controllers
      _searchCtrl.text = _searchQuery;
      _commandeSearchCtrl.text = _commandeSearchQuery;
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
    _commandeSearchCtrl.addListener(() {
      setState(() => _commandeSearchQuery = _commandeSearchCtrl.text.toLowerCase().trim());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    _commandeSearchCtrl.dispose();
    super.dispose();
  }

  void _changeTab(int index) {
    setState(() => _currentIndex = index);
    persistState();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F7),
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
              items: const [
                NavItem(icon: Icons.dashboard, label: 'Dashboard'),
                NavItem(icon: Icons.list_alt, label: 'Commandes'),
                NavItem(icon: Icons.people, label: 'Utilisateurs'),
                NavItem(icon: Icons.settings, label: 'Plus'),
              ],
            )
          : null,
    );
  }

  // ── Desktop sidebar rail ─────────────────────────────────────────────────

  Widget _buildSideRail() {
    return Container(
      width: 240,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.7),
        border: Border(
          right: BorderSide(
            color: const Color(0xFFD2D2D7).withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 40),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [const Color(0xFF0071E3), const Color(0xFF0077ED)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0071E3).withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.admin_panel_settings_outlined, size: 20, color: Colors.white),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Admin',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                    color: Color(0xFF1D1D1F),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          ...List.generate(_navItems.length, (i) {
            final item = _navItems[i];
            final selected = _currentIndex == i;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _changeTab(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: selected ? const Color(0xFF0071E3).withValues(alpha: 0.1) : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        selected ? item.activeIcon : item.icon,
                        size: 22,
                        color: selected ? const Color(0xFF0071E3) : const Color(0xFF86868B),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        item.label,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                          color: selected ? const Color(0xFF1D1D1F) : const Color(0xFF1D1D1F),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
          const Spacer(),
          // Notifications
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => Navigator.pushNamed(context, '/notifications'),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: const Row(
                  children: [
                    Icon(Icons.notifications_outlined, size: 22, color: Color(0xFF86868B)),
                    SizedBox(width: 12),
                    Text(
                      'Notifications',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                        color: Color(0xFF1D1D1F),
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          // Logout
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () async {
                await context.read<AppState>().signOut();
                if (mounted) Navigator.pushReplacementNamed(context, '/login');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: const Row(
                  children: [
                    Icon(Icons.logout, size: 22, color: Color(0xFFFF3B30)),
                    SizedBox(width: 12),
                    Text(
                      'Déconnexion',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w400,
                        color: Color(0xFFFF3B30),
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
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
              Flexible(
                child: Text(
                  _currentTitle,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.41),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              const SizedBox(width: 8),
              ...?_buildAppBarActions(),
            ],
          ),
        ),
      ),
    );
  }

  // ── Desktop header ───────────────────────────────────────────────────────

  Widget _buildDesktopHeader() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.7),
        border: Border(
          bottom: BorderSide(
            color: const Color(0xFFD2D2D7).withValues(alpha: 0.3),
            width: 1,
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(40, 24, 40, 20),
      child: Row(
        children: [
          Text(
            _currentTitle,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.6,
              color: Color(0xFF1D1D1F),
            ),
          ),
          const Spacer(),
          ...?_buildDesktopHeaderActions(),
        ],
      ),
    );
  }

  List<Widget>? _buildDesktopHeaderActions() {
    if (_currentIndex == 0) {
      return [
        _buildPartenaireFilterButton(),
      ];
    }
    if (_currentIndex == 1) {
      return [
        _buildPartenaireFilterButton(),
        const SizedBox(width: 8),
        Expanded(child: _buildDesktopCommandeSearch()),
        if (_commandeSearching)
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () {
              setState(() {
                _commandeSearching = false;
                _commandeSearchQuery = '';
                _commandeSearchCtrl.clear();
              });
            },
          ),
        if (!_commandeSearching)
          IconButton(
            icon: const Icon(Icons.search, size: 20),
            onPressed: () => setState(() => _commandeSearching = true),
          ),
      ];
    }
    if (_currentIndex == 2) {
      return [
        Expanded(child: _buildDesktopUserSearch()),
        PopupMenuButton<UserRole?>(
          icon: Icon(Icons.filter_list, color: _filterRole != null ? AppColors.primary : AppColors.tertiaryLabel),
          tooltip: 'Filtrer par rôle',
          onSelected: (role) => setState(() => _filterRole = role == UserRole.admin ? null : role),
          itemBuilder: (_) => [
            const PopupMenuItem(value: UserRole.admin, child: Text('Tous')),
            ...UserRole.values.where((r) => r != UserRole.admin).map((r) => PopupMenuItem(value: r, child: Text(r.label))),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CreateUserScreen())),
        ),
      ];
    }
    return null;
  }

  Widget _buildDesktopCommandeSearch() {
    if (!_commandeSearching) return const SizedBox.shrink();
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.secondaryFill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: TextField(
        controller: _commandeSearchCtrl,
        autofocus: true,
        style: const TextStyle(fontSize: 14, color: AppColors.label),
        decoration: const InputDecoration(
          hintText: 'Rechercher une commande...',
          hintStyle: TextStyle(color: AppColors.quaternaryLabel, fontSize: 14),
          border: InputBorder.none,
          icon: Icon(Icons.search, color: AppColors.quaternaryLabel, size: 18),
          isDense: true,
          contentPadding: EdgeInsets.symmetric(vertical: 8),
        ),
        onChanged: (v) => setState(() => _commandeSearchQuery = v),
      ),
    );
  }

  Widget _buildDesktopUserSearch() {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.secondaryFill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: TextField(
        controller: _searchCtrl,
        style: const TextStyle(fontSize: 14, color: AppColors.label),
        decoration: const InputDecoration(
          hintText: 'Rechercher un utilisateur...',
          hintStyle: TextStyle(color: AppColors.quaternaryLabel, fontSize: 14),
          border: InputBorder.none,
          icon: Icon(Icons.search, color: AppColors.quaternaryLabel, size: 18),
          isDense: true,
          contentPadding: EdgeInsets.symmetric(vertical: 8),
        ),
        onChanged: (v) => setState(() => _searchQuery = v),
      ),
    );
  }

  List<Widget>? _buildAppBarActions() {
    if (_currentIndex == 0) {
      return [
        _buildPartenaireFilterButton(),
        IconButton(
          icon: const Icon(Icons.notifications_outlined),
          onPressed: () => Navigator.pushNamed(context, '/notifications'),
        ),
        IconButton(
          icon: const Icon(Icons.logout),
          onPressed: () async {
            await context.read<AppState>().signOut();
            if (mounted) {
              Navigator.pushReplacementNamed(context, '/login');
            }
          },
        ),
      ];
    }
    if (_currentIndex == 1) {
      return [
        _buildPartenaireFilterButton(),
        if (_commandeSearching)
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () {
              setState(() {
                _commandeSearching = false;
                _commandeSearchQuery = '';
                _commandeSearchCtrl.clear();
              });
            },
          ),
      ];
    }
    if (_currentIndex == 2) {
      return [
        IconButton(
          icon: Icon(_isSearching ? Icons.close : Icons.search),
          onPressed: () {
            setState(() {
              _isSearching = !_isSearching;
              if (!_isSearching) {
                _searchQuery = '';
                _searchCtrl.clear();
              }
            });
          },
        ),
        PopupMenuButton<UserRole?>(
          icon: Icon(
            Icons.filter_list,
            color: _filterRole != null ? AppColors.primary : AppColors.tertiaryLabel,
          ),
          tooltip: 'Filtrer par rôle',
          onSelected: (role) => setState(() => _filterRole = role == UserRole.admin ? null : role),
          itemBuilder: (_) => [
            const PopupMenuItem(value: UserRole.admin, child: Text('Tous')),
            ...UserRole.values
                .where((r) => r != UserRole.admin)
                .map((r) => PopupMenuItem(value: r, child: Text(r.label))),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.add),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreateUserScreen()),
          ),
        ),
      ];
    }
    return null;
  }

  Widget _buildBody() {
    return switch (_currentIndex) {
      0 => _buildDashboard(),
      1 => _buildAllCommandes(),
      2 => _buildUsers(),
      _ => _buildMore(),
    };
  }

  Widget _buildDashboard() {
    final cache = context.watch<CommandeCacheProvider>();
    cache.subscribeAllCommandes();
    {
        var commandes = cache.get('all');
        if (_selectedPartenaireId != null) {
          commandes = commandes.where((c) => c.partenaireId == _selectedPartenaireId).toList();
        }
        final today = DateTime.now();
        final todayCommandes = commandes
            .where(
              (c) =>
                  c.createdAt.year == today.year &&
                  c.createdAt.month == today.month &&
                  c.createdAt.day == today.day,
            )
            .toList();

        final enCours = commandes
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

        return SingleChildScrollView(
          key: const PageStorageKey('admin_dashboard'),
          padding: EdgeInsets.symmetric(horizontal: _isWide ? 32 : 16, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionLabel('Vue d\'ensemble'),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: _isWide ? 4 : 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 1.05,
                children: [
                  _AppleStatCard(
                    title: 'Commandes aujourd\'hui',
                    value: '${todayCommandes.length}',
                    icon: Icons.shopping_cart_outlined,
                    color: AppColors.primary,
                  ),
                  _AppleStatCard(
                    title: 'En cours',
                    value: '$enCours',
                    icon: Icons.delivery_dining_outlined,
                    color: AppColors.enCours,
                  ),
                  _AppleStatCard(
                    title: 'Livrées aujourd\'hui',
                    value: '$livrees',
                    icon: Icons.check_circle_outline,
                    color: AppColors.livree,
                  ),
                  _AppleStatCard(
                    title: 'Total commandes',
                    value: '${commandes.length}',
                    icon: Icons.inventory_2_outlined,
                    color: AppColors.priseEnCharge,
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // Problèmes escaladés
              StreamBuilder<List<Commande>>(
                stream: CommandeService().getEscalatedIssues(),
                builder: (context, snap) {
                  final escalated = snap.data ?? [];
                  if (escalated.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _sectionLabel('Problèmes escaladés'),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${escalated.length}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.error.withValues(alpha: 0.2)),
                        ),
                        child: Column(
                          children: escalated.take(5).map((c) {
                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CommandeDetailScreen(commande: c),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: AppColors.error.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.error),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            c.client.name,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            c.issueReport ?? 'Problème signalé',
                                            style: const TextStyle(fontSize: 12, color: AppColors.secondaryLabel),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right, size: 18, color: AppColors.tertiaryLabel),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 28),
                    ],
                  );
                },
              ),

              _sectionLabel('Actions rapides'),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    _AppleActionRow(
                      icon: Icons.person_add_outlined,
                      iconColor: AppColors.primary,
                      label: 'Créer un utilisateur',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CreateUserScreen(),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 52),
                      child: Divider(height: 0.5, thickness: 0.5),
                    ),
                    _AppleActionRow(
                      icon: Icons.group_work_outlined,
                      iconColor: AppColors.primary,
                      label: 'Assignations multi-partenaires',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const MultiPartnerAssignmentsScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _buildPartenaireFilterButton() {
    return StreamBuilder<List<Partenaire>>(
      stream: _partenaireService.getAllPartenaires(),
      builder: (context, snapshot) {
        final partenaires = snapshot.data ?? [];
        final selectedName = _selectedPartenaireId == null
            ? 'Tous'
            : partenaires
                .where((p) => p.id == _selectedPartenaireId)
                .map((p) => p.name)
                .firstOrNull ?? _selectedPartenaireId!;
        return PopupMenuButton<String>(
          tooltip: 'Filtrer par partenaire',
          // Note: PopupMenuButton ne déclenche pas onSelected pour value=null
          // (Flutter interprète null comme "menu fermé"). On utilise '' comme
          // sentinelle pour "Tous les partenaires" et on le convertit en null.
          onSelected: (id) => setState(
              () => _selectedPartenaireId = id.isEmpty ? null : id),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _selectedPartenaireId != null
                  ? AppColors.primary.withValues(alpha: 0.08)
                  : AppColors.secondaryFill,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _selectedPartenaireId != null
                    ? AppColors.primary.withValues(alpha: 0.3)
                    : AppColors.separator,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.store_outlined,
                  size: 16,
                  color: _selectedPartenaireId != null ? AppColors.primary : AppColors.tertiaryLabel,
                ),
                const SizedBox(width: 6),
                Text(
                  selectedName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _selectedPartenaireId != null ? AppColors.primary : AppColors.label,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.arrow_drop_down, size: 18, color: AppColors.tertiaryLabel),
              ],
            ),
          ),
          itemBuilder: (_) => [
            PopupMenuItem<String>(
              value: '',
              child: Text(
                'Tous les partenaires',
                style: TextStyle(
                  fontWeight: _selectedPartenaireId == null ? FontWeight.w600 : FontWeight.normal,
                  color: _selectedPartenaireId == null ? AppColors.primary : null,
                ),
              ),
            ),
            ...partenaires.map((p) => PopupMenuItem<String>(
              value: p.id,
              child: Text(
                p.name,
                style: TextStyle(
                  fontWeight: _selectedPartenaireId == p.id ? FontWeight.w600 : FontWeight.normal,
                  color: _selectedPartenaireId == p.id ? AppColors.primary : null,
                ),
              ),
            )),
          ],
        );
      },
    );
  }

  List<Commande> _applyCommandeFilters(List<Commande> all) {
    var result = all;
    if (_selectedPartenaireId != null) {
      result = result.where((c) => c.partenaireId == _selectedPartenaireId).toList();
    }
    if (_commandePeriodFilter != _AdminPeriodFilter.all) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      result = result.where((c) {
        switch (_commandePeriodFilter) {
          case _AdminPeriodFilter.today:
            return c.createdAt.isAfter(today);
          case _AdminPeriodFilter.week:
            return c.createdAt.isAfter(today.subtract(const Duration(days: 7)));
          case _AdminPeriodFilter.all:
            return true;
        }
      }).toList();
    }
    if (_commandeStatusFilter != null) {
      result = result.where((c) => c.status == _commandeStatusFilter).toList();
    }
    if (_commandeSearchQuery.isNotEmpty) {
      final q = _commandeSearchQuery.toLowerCase();
      result = result.where((c) {
        return c.client.name.toLowerCase().contains(q) ||
            c.client.phone.toLowerCase().contains(q) ||
            c.produitNom.toLowerCase().contains(q) ||
            c.client.address.toLowerCase().contains(q) ||
            c.id.toLowerCase().contains(q);
      }).toList();
    }
    return result;
  }

  void _showCommandeFilterSheet() {
    CommandeStatus? tempStatus = _commandeStatusFilter;
    _AdminPeriodFilter tempPeriod = _commandePeriodFilter;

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
                    const Text('Filtres', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.41)),
                    TextButton(
                      onPressed: () {
                        setSheet(() {
                          tempStatus = null;
                          tempPeriod = _AdminPeriodFilter.all;
                        });
                      },
                      child: const Text('Réinitialiser', style: TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('PÉRIODE', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5)),
                const SizedBox(height: 8),
                CupertinoSlidingSegmentedControl<_AdminPeriodFilter>(
                  groupValue: tempPeriod,
                  onValueChanged: (v) => setSheet(() => tempPeriod = v ?? _AdminPeriodFilter.all),
                  children: {
                    for (final p in _AdminPeriodFilter.values)
                      p: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(p.label, style: const TextStyle(fontSize: 13)),
                      ),
                  },
                ),
                const SizedBox(height: 20),
                const Text('STATUT', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5)),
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
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _commandeStatusFilter = tempStatus;
                        _commandePeriodFilter = tempPeriod;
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
          color: selected ? AppColors.primary : AppColors.secondaryFill,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: selected ? Colors.white : AppColors.secondaryLabel,
          ),
        ),
      ),
    );
  }

  Widget _buildAllCommandes() {
    final isWide = _isWide;
    final hasFilter = _commandeStatusFilter != null || _commandePeriodFilter != _AdminPeriodFilter.all;

    return Column(
      children: [
        // Barre de recherche + filtre
        Padding(
          padding: EdgeInsets.fromLTRB(isWide ? 40 : 16, 12, isWide ? 40 : 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 1)),
                    ],
                  ),
                  child: TextField(
                    controller: _commandeSearchCtrl,
                    onChanged: (v) => setState(() => _commandeSearchQuery = v.toLowerCase()),
                    decoration: InputDecoration(
                      hintText: 'Rechercher client, téléphone, produit…',
                      hintStyle: const TextStyle(color: AppColors.quaternaryLabel, fontSize: 14),
                      prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.quaternaryLabel),
                      suffixIcon: _commandeSearchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18, color: AppColors.quaternaryLabel),
                              onPressed: () {
                                _commandeSearchCtrl.clear();
                                setState(() => _commandeSearchQuery = '');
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
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 1)),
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
                        child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.error, shape: BoxShape.circle)),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 1)),
                  ],
                ),
                child: IconButton(
                  icon: const Icon(Icons.add, color: AppColors.primary),
                  onPressed: () => showAdminCreateCommandeDialog(),
                  tooltip: 'Nouvelle commande',
                ),
              ),
            ],
          ),
        ),

        // Chips filtres actifs
        if (hasFilter)
          Padding(
            padding: EdgeInsets.fromLTRB(isWide ? 40 : 16, 6, isWide ? 40 : 16, 0),
            child: Row(
              children: [
                if (_commandePeriodFilter != _AdminPeriodFilter.all)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_commandePeriodFilter.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: () => setState(() => _commandePeriodFilter = _AdminPeriodFilter.all),
                            child: const Icon(Icons.close, size: 14, color: AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_commandeStatusFilter != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_commandeStatusFilter!.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                        const SizedBox(width: 4),
                        GestureDetector(
                          onTap: () => setState(() => _commandeStatusFilter = null),
                          child: const Icon(Icons.close, size: 14, color: AppColors.primary),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

        // Liste (from cache — no spinner on rebuild)
        Expanded(
          child: Builder(
            builder: (context) {
              final cache = context.watch<CommandeCacheProvider>();
              cache.subscribeAllCommandes();

              if (!cache.isReady('all')) {
                return const CommandeListShimmer();
              }

              final all = cache.get('all');
              final commandes = _applyCommandeFilters(all);

              if (commandes.isEmpty) {
                return Center(
                  child: EmptyStateWidget(
                    icon: all.isEmpty ? Icons.inbox : Icons.search_off,
                    title: all.isEmpty ? 'Aucune commande' : 'Aucun résultat',
                    subtitle: all.isEmpty ? null : 'Modifiez vos filtres ou votre recherche',
                  ),
                );
              }

              return ListView.builder(
                key: const PageStorageKey('admin_commandes'),
                padding: EdgeInsets.only(top: 16, bottom: 80, left: isWide ? 40 : 0, right: isWide ? 40 : 0),
          itemCount: commandes.length,
          itemBuilder: (context, index) {
            final c = commandes[index];
            const canEdit = true; // admin peut modifier toutes les commandes, y compris livrées
            final canConfirmFunds = _canAdminConfirmPlatformFunds(c);
            final showAVerser = _isAVerser(c);
            
            final actions = <Widget>[];
            if (canEdit) {
              actions.add(
                _AppleActionButton(
                  icon: Icons.edit_outlined,
                  label: 'Modifier',
                  color: const Color(0xFF0071E3),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EditCommandeScreen(commande: c),
                    ),
                  ),
                ),
              );
            }
            if (canConfirmFunds) {
              actions.add(
                _AppleActionButton(
                  icon: Icons.verified_user,
                  label: 'Confirmer réception',
                  color: const Color(0xFF34C759),
                  onPressed: () => _confirmFundsReceived(c),
                ),
              );
            }
            if (showAVerser) {
              actions.add(
                _AppleActionButton(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'À verser',
                  color: const Color(0xFFFF9500),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const FinancesScreen()),
                  ),
                ),
              );
            }
            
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
              actions: actions.isNotEmpty ? actions : null,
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

  Widget _buildUsers() {
    return StreamBuilder<List<AppUser>>(
      stream: _userService.getAllUsers(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const CommandeListShimmer(itemCount: 8);
        }

        final allUsers = snapshot.data ?? [];
        var users = allUsers;
        if (_filterRole != null) {
          users = users.where((u) => u.role == _filterRole).toList();
        }
        if (_searchQuery.isNotEmpty) {
          users = users
              .where(
                (u) =>
                    u.displayName.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    ) ||
                    u.email.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    ) ||
                    u.role.label.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    ),
              )
              .toList();
        }

        return users.isEmpty
            ? const EmptyStateWidget(
                icon: Icons.people_outline,
                title: 'Aucun utilisateur',
              )
            : ListView.separated(
                key: const PageStorageKey('admin_users'),
                padding: EdgeInsets.symmetric(
                  horizontal: _isWide ? 32 : 16,
                  vertical: 8,
                ),
                itemCount: users.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final u = users[index];
                  final roleColor = _getRoleColor(u.role);
                  return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ManageUsersScreen(user: u),
                        ),
                      ),
                      child: SizedBox(
                        height: 100,
                        child: Container(
                          decoration: BoxDecoration(
                            color: u.isActive ? Colors.white : AppColors.secondaryFill,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Photo on the left
                              SizedBox(
                                width: 90,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: roleColor.withValues(alpha: 0.12),
                                    image: u.photoUrl != null && u.photoUrl!.isNotEmpty
                                        ? DecorationImage(
                                            image: NetworkImage(u.photoUrl!),
                                            fit: BoxFit.cover,
                                          )
                                        : null,
                                  ),
                                  child: u.photoUrl == null || u.photoUrl!.isEmpty
                                      ? Center(
                                          child: Text(
                                            u.displayName.isNotEmpty
                                                ? u.displayName[0].toUpperCase()
                                                : '?',
                                            style: TextStyle(
                                              color: roleColor,
                                              fontSize: 28,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                              ),

                              // Info on the right
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Name + role badge + menu
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              u.displayName,
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w500,
                                                letterSpacing: -0.41,
                                                color: u.isActive ? AppColors.label : AppColors.tertiaryLabel,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: roleColor.withValues(alpha: 0.1),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              u.role.label,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                                color: roleColor,
                                              ),
                                            ),
                                          ),
                                          PopupMenuButton<String>(
                                            onSelected: (action) => _handleUserAction(action, u),
                                            icon: Icon(Icons.more_vert, color: AppColors.quaternaryLabel, size: 18),
                                            padding: EdgeInsets.zero,
                                            itemBuilder: (ctx) => [
                                              if (u.role == UserRole.partenaire)
                                                const PopupMenuItem(
                                                  value: 'delete_partenaire',
                                                  child: Text('Supprimer', style: TextStyle(color: Colors.red)),
                                                )
                                              else
                                                PopupMenuItem(
                                                  value: u.isActive ? 'block' : 'activate',
                                                  child: Text(u.isActive ? 'Bloquer' : 'Activer'),
                                                ),
                                              if (u.isLocked)
                                                const PopupMenuItem(value: 'unlock', child: Text('Déverrouiller')),
                                              if (u.role == UserRole.closeuse ||
                                                  u.role == UserRole.livreur ||
                                                  u.role == UserRole.gestionnaireStock ||
                                                  u.role == UserRole.secretaire)
                                                const PopupMenuItem(value: 'reassign', child: Text('Réassigner')),
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        u.email,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.tertiaryLabel,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const Spacer(),
                                      if (!u.isActive)
                                        Text(
                                          'Inactif',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.error.withValues(alpha: 0.8),
                                            fontWeight: FontWeight.w500,
                                            letterSpacing: -0.1,
                                          ),
                                        )
                                      else
                                        Text(
                                          'Actif',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.success.withValues(alpha: 0.8),
                                            fontWeight: FontWeight.w500,
                                            letterSpacing: -0.1,
                                          ),
                                        ),
                                    ],
                                  ),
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
    );
  }

  Widget _buildMore() {
    return ListView(
      key: const PageStorageKey('admin_more'),
      padding: EdgeInsets.symmetric(horizontal: _isWide ? 32 : 16, vertical: 20),
      children: [
        _sectionLabel('Gestion'),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _AppleActionRow(
                icon: Icons.group_work_outlined,
                iconColor: AppColors.primary,
                label: 'Assignations multi-partenaires',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const MultiPartnerAssignmentsScreen(),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 52),
                child: Divider(height: 0.5, thickness: 0.5),
              ),
              _AppleActionRow(
                icon: Icons.map_outlined,
                iconColor: AppColors.primary,
                label: 'Gestion des zones',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ManageZonesScreen()),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 52),
                child: Divider(height: 0.5, thickness: 0.5),
              ),
              _AppleActionRow(
                icon: Icons.inventory_2_outlined,
                iconColor: AppColors.primary,
                label: 'Catalogues produits',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CatalogueAdminScreen()),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 52),
                child: Divider(height: 0.5, thickness: 0.5),
              ),
              _AppleActionRow(
                icon: Icons.warehouse_outlined,
                iconColor: AppColors.enCours,
                label: 'Gestion de stock',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const GestionnaireStockDashboard()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        _sectionLabel('Analyse'),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _AppleActionRow(
                icon: Icons.bar_chart_outlined,
                iconColor: AppColors.primary,
                label: 'Statistiques',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const StatsScreen()),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 52),
                child: Divider(height: 0.5, thickness: 0.5),
              ),
              _AppleActionRow(
                icon: Icons.account_balance_wallet_outlined,
                iconColor: AppColors.primary,
                label: 'Finances',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const FinancesScreen()),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 52),
                child: Divider(height: 0.5, thickness: 0.5),
              ),
              _AppleActionRow(
                icon: Icons.history_outlined,
                iconColor: AppColors.primary,
                label: 'Journal d\'activité',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ActivityLogScreen()),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        _sectionLabel('Autre'),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _AppleActionRow(
                icon: Icons.settings_outlined,
                iconColor: AppColors.quaternaryLabel,
                label: 'Paramètres',
                onTap: () {},
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _getRoleColor(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return AppColors.error;
      case UserRole.partenaire:
        return AppColors.priseEnCharge;
      case UserRole.closeuse:
        return const Color(0xFF5AC8FA); // iOS teal
      case UserRole.livreur:
        return AppColors.primary;
      case UserRole.gestionnaireStock:
        return AppColors.enCours;
      case UserRole.secretaire:
        return const Color(0xFFAF52DE); // iOS purple
    }
  }

  void _handleUserAction(String action, AppUser user) async {
    final adminId = context.read<AppState>().userId;

    switch (action) {
      case 'block':
        await _userService.toggleUserActive(user.id, false, user.role, adminId);
        if (mounted) showSnackBar(context, 'Utilisateur bloqué');
        break;
      case 'activate':
        await _userService.toggleUserActive(user.id, true, user.role, adminId);
        if (mounted) showSnackBar(context, 'Utilisateur activé');
        break;
      case 'unlock':
        await _userService.unlockUser(user.id, user.role, adminId);
        if (mounted) showSnackBar(context, 'Compte déverrouillé');
        break;
      case 'reassign':
        _showReassignDialog(user);
        break;
      case 'delete_partenaire':
        _confirmDeletePartenaire(user);
        break;
    }
  }

  void _confirmDeletePartenaire(AppUser user) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer le partenaire'),
        content: Text(
          'Supprimer "${user.displayName}" ?\n\n'
          'Cela va aussi :\n'
          '• Supprimer tous ses produits du catalogue\n'
          '• Marquer tous les stocks associés comme supprimés\n'
          '• Retirer ce partenaire de tous les utilisateurs assignés\n\n'
          'Cette action est irréversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await _partenaireService.deletePartenaire(
                  partenaireId: user.id,
                  partenaireName: user.displayName,
                  adminId: context.read<AppState>().userId,
                );
                if (mounted) {
                  showSnackBar(context, '"${user.displayName}" supprimé avec succès');
                }
              } catch (e) {
                if (mounted) {
                  showSnackBar(context, 'Erreur: $e');
                }
              }
            },
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }

  void _showReassignDialog(AppUser user) {
    final adminId = context.read<AppState>().userId;
    final scaffoldCtx = context;
    showDialog(
      context: scaffoldCtx,
      builder: (ctx) {
        String? selectedPartenaireId;
        return AlertDialog(
          title: Text('Réassigner ${user.displayName}'),
          content: StreamBuilder<List<Partenaire>>(
            stream: _partenaireService.getActivePartenaires(),
            builder: (context, snapshot) {
              final partenaires = snapshot.data ?? [];
              return DropdownButtonFormField<String>(
                decoration: const InputDecoration(
                  labelText: 'Partenaire',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(10)),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: AppColors.secondaryFill,
                ),
                value: user.partenaireId,
                items: partenaires
                    .map(
                      (p) => DropdownMenuItem(value: p.id, child: Text(p.name)),
                    )
                    .toList(),
                onChanged: (v) => selectedPartenaireId = v,
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (selectedPartenaireId != null) {
                  await _userService.assignToPartenaire(
                    userId: user.id,
                    partenaireId: selectedPartenaireId!,
                    role: user.role,
                    adminId: adminId,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  showSnackBar(scaffoldCtx, 'Utilisateur réassigné');
                }
              },
              child: const Text('Réassigner'),
            ),
          ],
        );
      },
    );
  }

  bool _canAdminConfirmPlatformFunds(Commande c) {
    return c.status == CommandeStatus.livree &&
        c.fundsRemittedToPlatformAt != null &&
        c.platformFundsConfirmedAt == null;
  }

  bool _isAVerser(Commande c) {
    final paid = c.paymentStatus == PaymentStatus.payeEspeces ||
        c.paymentStatus == PaymentStatus.payeWave ||
        c.paymentStatus == PaymentStatus.remis;
    final settled = c.partnerSettlementAt != null ||
        c.paymentStatus == PaymentStatus.remis;
    return c.status == CommandeStatus.livree &&
        c.platformFundsConfirmedAt != null &&
        paid &&
        !settled;
  }

  Future<void> _confirmFundsReceived(Commande c) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Confirmer la réception',
      message:
          'Confirmer que la plateforme a bien reçu les fonds de cette commande ?',
      confirmText: 'Confirmer',
    );
    if (confirmed != true) return;
    try {
      final adminId = context.read<AppState>().userId;
      await _commandeService.confirmFundsReceivedByPlatform(
        commandeId: c.id,
        userId: adminId,
      );
      if (mounted) showSnackBar(context, 'Réception des fonds confirmée');
    } catch (e) {
      if (mounted) showSnackBar(context, 'Erreur: $e');
    }
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.tertiaryLabel,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _AppleStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _AppleStatCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.41,
              color: AppColors.label,
            ),
          ),
          Text(
            title,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.tertiaryLabel,
              letterSpacing: -0.1,
              height: 1.2,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _AppleActionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  const _AppleActionRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(icon, size: 17, color: iconColor),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  letterSpacing: -0.41,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.quaternaryLabel, size: 20),
          ],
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

class _AppleActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  const _AppleActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(
              color: color.withValues(alpha: 0.3),
              width: 1,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: color,
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _AdminPeriodFilter {
  all,
  today,
  week;

  String get label {
    switch (this) {
      case _AdminPeriodFilter.all:
        return 'Toutes';
      case _AdminPeriodFilter.today:
        return "Aujourd'hui";
      case _AdminPeriodFilter.week:
        return '7 derniers jours';
    }
  }
}
