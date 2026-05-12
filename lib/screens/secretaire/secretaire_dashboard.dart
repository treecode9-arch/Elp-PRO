import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../providers/commande_cache_provider.dart';
import '../../services/commande_service.dart';
import '../../services/catalogue_service.dart';
import '../../services/partenaire_service.dart';
import '../../services/zone_service.dart';
import '../../models/commande.dart';
import '../../models/enums.dart';
import '../../models/produit_catalogue.dart';
import '../../models/partenaire.dart';
import '../../models/zone.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/shimmer_loading.dart';
import '../../widgets/animated_nav_bar.dart';
import '../../widgets/app_lifecycle_mixin.dart';
import '../../config/app_constants.dart';
import '../../utils/helpers.dart';
import '../../widgets/address_autocomplete_field.dart';
import '../shared/commande_detail_screen.dart';

class SecretaireDashboard extends StatefulWidget {
  const SecretaireDashboard({super.key});

  @override
  State<SecretaireDashboard> createState() => _SecretaireDashboardState();
}

class _SecretaireDashboardState extends State<SecretaireDashboard> with WidgetsBindingObserver, AppLifecycleRestorationMixin {
  final CommandeService _commandeService = CommandeService();
  final CatalogueService _catalogueService = CatalogueService();
  final PartenaireService _partenaireService = PartenaireService();
  int _currentIndex = 0;

  // Recherche & filtres
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  CommandeStatus? _statusFilter;
  _SecPeriodFilter _periodFilter = _SecPeriodFilter.all;

  // ── State Restoration Methods ─────────────────────────────────────────────

  @override
  String get restorationKey => 'secretaire';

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
          _periodFilter = _SecPeriodFilter.values.byName(state['periodFilter']);
        } catch (e) {
          _periodFilter = _SecPeriodFilter.all;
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

  List<Commande> _applyFilters(List<Commande> all) {
    var result = all;
    if (_periodFilter != _SecPeriodFilter.all) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      result = result.where((c) {
        switch (_periodFilter) {
          case _SecPeriodFilter.today:
            return c.createdAt.isAfter(today);
          case _SecPeriodFilter.week:
            return c.createdAt.isAfter(today.subtract(const Duration(days: 7)));
          case _SecPeriodFilter.all:
            return true;
        }
      }).toList();
    }
    if (_statusFilter != null) {
      result = result.where((c) => c.status == _statusFilter).toList();
    }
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
    _SecPeriodFilter tempPeriod = _periodFilter;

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
                      onPressed: () => setSheet(() { tempStatus = null; tempPeriod = _SecPeriodFilter.all; }),
                      child: const Text('Réinitialiser', style: TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('PÉRIODE', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5)),
                const SizedBox(height: 8),
                CupertinoSlidingSegmentedControl<_SecPeriodFilter>(
                  groupValue: tempPeriod,
                  onValueChanged: (v) => setSheet(() => tempPeriod = v ?? _SecPeriodFilter.all),
                  children: {
                    for (final p in _SecPeriodFilter.values)
                      p: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(p.label, style: const TextStyle(fontSize: 13))),
                  },
                ),
                const SizedBox(height: 20),
                const Text('STATUT', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel, letterSpacing: 0.5)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8, runSpacing: 6,
                  children: [
                    _filterChip('Tous', tempStatus == null, () => setSheet(() => tempStatus = null)),
                    ...CommandeStatus.values.map(
                      (s) => _filterChip(s.label, tempStatus == s, () => setSheet(() => tempStatus = s)),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity, height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() { _statusFilter = tempStatus; _periodFilter = tempPeriod; });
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
        child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: selected ? Colors.white : AppColors.secondaryLabel)),
      ),
    );
  }

  // ── Scaffold ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final partenaires = appState.partenaireIds;
    final partenaireActif = appState.partenaireId;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Secrétaire',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.41),
        ),
        actions: [
          StreamBuilder<List<Partenaire>>(
            stream: _partenaireService.getActivePartenaires(),
            builder: (context, snapshot) {
              final partenairesActifs = snapshot.data ?? const <Partenaire>[];
              final nameById = {for (final p in partenairesActifs) p.id: p.name};
              final activeIds = partenaires.where((id) => nameById.containsKey(id)).toList();
              if (activeIds.length <= 1) return const SizedBox.shrink();
              return PopupMenuButton<String>(
                tooltip: 'Changer de partenaire',
                icon: const Icon(Icons.business, size: 22),
                onSelected: (id) => appState.setPartenaireActif(id),
                itemBuilder: (_) => activeIds
                    .map(
                      (id) => PopupMenuItem<String>(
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
                      ),
                    )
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
      body: _buildCurrentTab(),
      bottomNavigationBar: AnimatedNavBar(
        currentIndex: _currentIndex,
        onTap: (i) => _changeTab(i),
        items: const [
          NavItem(icon: Icons.list_alt, label: 'Commandes'),
          NavItem(icon: Icons.person, label: 'Profil'),
        ],
      ),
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

  // ── Liste des commandes ────────────────────────────────────────────────────


  Widget _buildCommandesList() {
    final partenaireId = context.read<AppState>().partenaireId;
    final hasFilter = _statusFilter != null || _periodFilter != _SecPeriodFilter.all;

    return Column(
      children: [
        // ── Barre de recherche + filtre + ajout ──────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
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
              const SizedBox(width: 4),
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
                      onPressed: () => _showFilterSheet(),
                      tooltip: 'Filtres',
                    ),
                    if (hasFilter)
                      Positioned(right: 8, top: 8, child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.error, shape: BoxShape.circle))),
                  ],
                ),
              ),
              const SizedBox(width: 4),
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
                  onPressed: () => _showCreateCommandeDialog(),
                  tooltip: 'Nouvelle commande',
                ),
              ),
            ],
          ),
        ),

        // ── Chips filtres actifs ──────────────────────────────
        if (hasFilter)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Row(
              children: [
                if (_periodFilter != _SecPeriodFilter.all)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(_periodFilter.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                        const SizedBox(width: 4),
                        GestureDetector(onTap: () => setState(() => _periodFilter = _SecPeriodFilter.all), child: const Icon(Icons.close, size: 14, color: AppColors.primary)),
                      ]),
                    ),
                  ),
                if (_statusFilter != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(_statusFilter!.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.primary)),
                      const SizedBox(width: 4),
                      GestureDetector(onTap: () => setState(() => _statusFilter = null), child: const Icon(Icons.close, size: 14, color: AppColors.primary)),
                    ]),
                  ),
              ],
            ),
          ),

        // ── Liste (from cache — no spinner on rebuild) ─────────────────────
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
              final commandes = _applyFilters(all);

              if (commandes.isEmpty) {
                return Center(
                  child: EmptyStateWidget(
                    icon: all.isEmpty ? Icons.inbox_outlined : Icons.search_off,
                    title: all.isEmpty ? 'Aucune commande' : 'Aucun résultat',
                    subtitle: all.isEmpty
                        ? 'Appuyez sur + pour créer une commande'
                        : 'Modifiez vos filtres ou votre recherche',
                  ),
                );
              }

              return ListView.builder(
                key: const PageStorageKey('sec_commandes'),
                padding: const EdgeInsets.only(top: 8, bottom: 80),
                itemCount: commandes.length,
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

  // ── Profil ─────────────────────────────────────────────────────────────────

  Widget _buildProfile() {
    final appState = context.watch<AppState>();
    final user = appState.currentUser;
    return ListView(
      key: const PageStorageKey('sec_profile'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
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
                user?.displayName ?? 'Secrétaire',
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
              _infoRow(Icons.badge_outlined, 'Rôle', user?.role.name ?? 'secretaire'),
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

  // ── Dialogue création commande ─────────────────────────────────────────────

  void _showCreateCommandeDialog() {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final phone2Ctrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final landmarkCtrl = TextEditingController();
    final deliveryFeeCtrl = TextEditingController(text: '0');
    final noteCtrl = TextEditingController();
    String? selectedPartenaireId;
    String? selectedZoneId;
    DeliveryFeeChargedTo? selectedDeliveryFeeChargedTo =
        DeliveryFeeChargedTo.client;

    // Multi-product lignes
    final lignes = <_LigneDialogEntry>[];

    final appState = context.read<AppState>();
    final partenaires = appState.partenaireIds;
    selectedPartenaireId = appState.partenaireId;
    String partenaireCountry = 'SN';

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
        });
      }
    });

    // Pre-fetch country for the initially selected partner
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
                      if (partenaires.length > 1) ...[
                        _formSectionLabel('PARTENAIRE'),
                        const SizedBox(height: 6),
                        StreamBuilder<List<Partenaire>>(
                          stream: _partenaireService.getActivePartenaires(),
                          builder: (context, snap) {
                            final all = snap.data ?? const <Partenaire>[];
                            final assigned = all.where((p) => partenaires.contains(p.id)).toList();
                            // Update country for current selection
                            final current = assigned.where((p) => p.id == selectedPartenaireId).firstOrNull;
                            if (current != null && partenaireCountry != current.country) {
                              partenaireCountry = current.country;
                            }
                            return DropdownButtonFormField<String>(
                              key: ValueKey('partner_$selectedPartenaireId'),
                              value: selectedPartenaireId,
                              isExpanded: true,
                              decoration: _formFieldDecoration(Icons.business_outlined, 'Partenaire *'),
                              items: assigned
                                  .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name)))
                                  .toList(),
                              onChanged: (v) {
                                final selected = assigned.where((p) => p.id == v).firstOrNull;
                                setDialogState(() {
                                  selectedPartenaireId = v;
                                  partenaireCountry = selected?.country ?? 'SN';
                                  selectedZoneId = null;
                                  dialogZones = [];
                                  lignes.clear();

                                });
                              },
                              validator: (v) => v == null ? 'Partenaire requis' : null,
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                      ],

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
                      // Zone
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
                            items: zones
                                .map((z) => DropdownMenuItem(value: z.id, child: Text(z.name)))
                                .toList(),
                            onChanged: (v) {
                              setDialogState(() {
                                selectedZoneId = v;
                                final zone = zones.firstWhere((z) => z.id == v);
                                deliveryFeeCtrl.text = zone.defaultDeliveryFee.toStringAsFixed(0);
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
                      DropdownButtonFormField<DeliveryFeeChargedTo>(
                        value: selectedDeliveryFeeChargedTo,
                        decoration: _formFieldDecoration(Icons.local_shipping_outlined, "Frais d'expédition *"),
                        items: DeliveryFeeChargedTo.values
                            .map((v) => DropdownMenuItem(value: v, child: Text(v.label)))
                            .toList(),
                        onChanged: (v) => selectedDeliveryFeeChargedTo = v,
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
                            deliveryFeeCtrl: deliveryFeeCtrl,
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

  // ── Soumission commande ────────────────────────────────────────────────────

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
    required TextEditingController deliveryFeeCtrl,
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
    final charged = deliveryFeeChargedTo ?? DeliveryFeeChargedTo.client;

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
    final totalAmount =
        sousTotal +
        (charged == DeliveryFeeChargedTo.client ? deliveryFee : 0);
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
}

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

enum _SecPeriodFilter {
  all,
  today,
  week;

  String get label {
    switch (this) {
      case _SecPeriodFilter.all:
        return 'Toutes';
      case _SecPeriodFilter.today:
        return "Aujourd'hui";
      case _SecPeriodFilter.week:
        return '7 derniers jours';
    }
  }
}
