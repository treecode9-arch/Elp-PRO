import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../providers/commande_cache_provider.dart';
import '../../services/commande_service.dart';
import '../../services/storage_service.dart';
import '../../services/partner_settlement_service.dart';
import '../../services/partenaire_service.dart';
import 'partner_settlement_detail_screen.dart';
import '../../services/user_service.dart';
import '../../models/commande.dart';
import '../../models/partenaire.dart';
import '../../models/partner_settlement.dart';
import '../../models/user.dart';
import '../../models/enums.dart';
import '../../utils/helpers.dart';
import '../../config/app_constants.dart';
import '../../widgets/common_widgets.dart';

class FinancesScreen extends StatefulWidget {
  const FinancesScreen({super.key});

  @override
  State<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends State<FinancesScreen> {
  final CommandeService _commandeService = CommandeService();
  final PartnerSettlementService _partnerSettlementService =
      PartnerSettlementService();
  final ImagePicker _imagePicker = ImagePicker();
  static const double _livreurCommissionRate = 0.10;
  _PeriodFilter _period = _PeriodFilter.month;
  String? _selectedPartenaireId; // null = vue globale

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;
    return Scaffold(
      appBar: isWide ? null : AppBar(title: const Text('Finances')),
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
            'Finances',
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

    if (isAdmin) {
      return _buildAdminView();
    } else {
      return _buildPartenaireView(partenaireId);
    }
  }

  // ── Vue Partenaire ────────────────────────────────────────────────────────
  Widget _buildPartenaireView(String partenaireId) {
    return StreamBuilder<Partenaire?>(
      stream: PartenaireService().watchPartenaireById(partenaireId),
      builder: (context, partSnap) {
        final isAdminViewer =
            context.watch<AppState>().userRole == UserRole.admin;
        if (partSnap.connectionState == ConnectionState.waiting &&
            !partSnap.hasData) {
          return const LoadingWidget();
        }
        final partenaire = partSnap.data;

        return Builder(
          builder: (context) {
            final cache = context.watch<CommandeCacheProvider>();
            final cacheKey = CommandeCacheProvider.keyPartenaire(partenaireId);
            cache.subscribeByPartenaire(partenaireId);

            if (!cache.isReady(cacheKey)) {
              return const LoadingWidget();
            }

            final all = cache.get(cacheKey);
            final livrees = _extractDeliveredForPeriod(all);

            double totalRecettes = 0;
            double totalShippingPartenaire = 0;
            double totalNetCalcule = 0;
            double totalNetRemis = 0;
            final eligibleCommandes = <Commande>[];
            double eligibleTotalRecettes = 0;
            double eligibleTotalShipping = 0;
            double eligibleTotalStorage = 0;
            double eligibleTotalNet = 0;
            for (final c in livrees) {
              final breakdown = _buildCommandeFinanceBreakdown(c, partenaire);
              totalRecettes += breakdown.recettesBrutes;
              totalShippingPartenaire += breakdown.shippingFeePartenaire;
              totalNetCalcule += breakdown.netPartenaire;
              if (_isPartnerSettlementDone(c)) {
                totalNetRemis += breakdown.netPartenaire;
              }
              if (_isEligibleForGroupedPartnerSettlement(c)) {
                eligibleCommandes.add(c);
                eligibleTotalRecettes += breakdown.recettesBrutes;
                eligibleTotalShipping += breakdown.shippingFeePartenaire;
                eligibleTotalStorage += breakdown.fraisStockage;
                eligibleTotalNet += breakdown.netPartenaire;
              }
            }

            final fraisActifs = partenaire?.fraisStockageActif ?? false;
            final tauxStockage = partenaire?.fraisStockagePourcentage ?? 0.0;
            final montantFrais = fraisActifs
                ? totalRecettes * (tauxStockage / 100)
                : 0.0;
            final soldeARecevoir = _clampMoney(totalNetCalcule - totalNetRemis);

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(_isWide ? 32 : 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _PeriodSelector(
                        value: _period,
                        onChanged: (p) => setState(() => _period = p),
                      ),
                      const SizedBox(height: 20),

                      // ── Résumé financier partenaire ───────────────────
                      Text(
                        'Récapitulatif',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),

                  // Carte principale : solde à recevoir
                  Card(
                    color: AppColors.primary,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Solde à recevoir',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            formatCurrency(soldeARecevoir),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Net calcule ${formatCurrency(totalNetCalcule)} · deja remis ${formatCurrency(totalNetRemis)}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                          if (fraisActifs) ...[
                            const SizedBox(height: 6),
                            Text(
                              'dont ${tauxStockage.toStringAsFixed(0)}% frais de stockage déduits (${formatCurrency(montantFrais)})',
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Détail : recettes brutes + nb livraisons
                  Row(
                    children: [
                      Expanded(
                        child: _FinanceCard(
                          title: 'Recettes brutes',
                          amount: totalRecettes,
                          icon: Icons.account_balance_wallet,
                          color: Colors.teal,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _FinanceCard(
                          title: 'Commandes livrées',
                          amount: livrees.length.toDouble(),
                          icon: Icons.check_circle,
                          color: AppColors.livree,
                          isCurrency: false,
                          suffix: ' cmd',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  StreamBuilder<List<PartnerSettlement>>(
                    stream: _partnerSettlementService
                        .watchSettlementsByPartenaire(partenaireId),
                    builder: (context, settlementSnap) {
                      final settlements = _filterSettlementsForPeriod(
                        settlementSnap.data ?? const [],
                      );
                      return _buildPartnerSettlementWorkflowSection(
                        partenaire: partenaire,
                        settlements: settlements,
                        eligibleCommandes: eligibleCommandes,
                        eligibleTotalRecettes: eligibleTotalRecettes,
                        eligibleTotalShippingFees: eligibleTotalShipping,
                        eligibleTotalStorageFees: eligibleTotalStorage,
                        eligibleNetAmount: eligibleTotalNet,
                        isAdminViewer: isAdminViewer,
                      );
                    },
                  ),

                  // Frais d'expédition plateforme à la charge du partenaire
                  if (totalShippingPartenaire > 0) ...[
                    const SizedBox(height: 8),
                    Card(
                      color: Colors.purple.shade50,
                      child: ListTile(
                        leading: Icon(
                          Icons.local_shipping_outlined,
                          color: Colors.purple.shade700,
                        ),
                        title: Text(
                          'Frais d\'expédition plateforme',
                          style: TextStyle(
                            color: Colors.purple.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: Text(
                          '− ${formatCurrency(totalShippingPartenaire)}',
                          style: TextStyle(
                            color: Colors.purple.shade900,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],

                  // Frais de stockage (si actifs) — card dédiée
                  if (fraisActifs) ...[
                    const SizedBox(height: 8),
                    Card(
                      color: Colors.orange.shade50,
                      child: ListTile(
                        leading: Icon(
                          Icons.warehouse_outlined,
                          color: Colors.orange.shade700,
                        ),
                        title: Text(
                          'Frais de stockage (${tauxStockage.toStringAsFixed(0)}%)',
                          style: TextStyle(
                            color: Colors.orange.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: Text(
                          '− ${formatCurrency(montantFrais)}',
                          style: TextStyle(
                            color: Colors.orange.shade900,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),

                  // ── Liste commandes livrées ───────────────────────
                  Text(
                    'Détail des commandes livrées (${livrees.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (livrees.isEmpty)
                    const EmptyStateWidget(
                      icon: Icons.receipt_long_outlined,
                      title: 'Aucune livraison',
                      subtitle: 'Aucune commande livrée sur cette période.',
                    )
                  else
                    _CommandeListView(livrees: livrees),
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

  // ── Vue Admin ─────────────────────────────────────────────────────────────
  Widget _buildAdminView() {
    return StreamBuilder<List<Partenaire>>(
      stream: PartenaireService().getActivePartenaires(),
      builder: (context, partSnap) {
        final partenaires = partSnap.data ?? [];

        // Si un partenaire est sélectionné, afficher sa vue détaillée
        if (_selectedPartenaireId != null) {
          return Column(
            children: [
              _buildPartenaireSelector(partenaires),
              Expanded(child: _buildPartenaireView(_selectedPartenaireId!)),
            ],
          );
        }

        // Vue globale plateforme
        return Builder(
          builder: (context) {
            final cache = context.watch<CommandeCacheProvider>();
            cache.subscribeAllCommandesForFinances();

            if (!cache.isReady('all_finances')) {
              return const LoadingWidget();
            }

            final all = cache.get('all_finances');
            final livrees = _extractDeliveredForPeriod(all);
            final partenaireById = {for (final p in partenaires) p.id: p};
            final summariesByPartenaire =
                <String, _PartnerReconciliationAccumulator>{};

            double totalCollecte = 0;
            double especes = 0;
            double wave = 0;
            double totalCommissionLivreurs = 0;
            double totalFundsRemittedToPlatform = 0;
            double totalFundsConfirmedByPlatform = 0;
            double totalNetAReverser = 0;
            double totalNetDejaRemis = 0;

            for (final c in livrees) {
              totalCollecte += c.totalAmount;
              switch (c.paymentStatus) {
                case PaymentStatus.payeEspeces:
                  especes += c.totalAmount;
                case PaymentStatus.payeWave:
                  wave += c.totalAmount;
                default:
                  break;
              }
              if (c.deliveryFee > 0) {
                totalCommissionLivreurs += _livreurCommission(c.deliveryFee);
              }
              if (c.fundsRemittedToPlatformAt != null) {
                totalFundsRemittedToPlatform += _platformFundsRemitted(c);
              }
              if (_isPlatformFundsConfirmed(c)) {
                totalFundsConfirmedByPlatform += _platformFundsRemitted(c);
              }

              final partenaire = partenaireById[c.partenaireId];
              final breakdown = _buildCommandeFinanceBreakdown(c, partenaire);
              totalNetAReverser += breakdown.netPartenaire;
              if (_isPartnerSettlementDone(c)) {
                totalNetDejaRemis += breakdown.netPartenaire;
              }

              final summary = summariesByPartenaire.putIfAbsent(
                c.partenaireId,
                () => _PartnerReconciliationAccumulator(
                  partenaireId: c.partenaireId,
                  partenaireName:
                      partenaire?.name ??
                      'Partenaire ${c.partenaireId.substring(0, 6)}',
                ),
              );
              summary.add(
                c,
                breakdown,
                platformFundsRemitted: c.fundsRemittedToPlatformAt != null
                    ? _platformFundsRemitted(c)
                    : 0.0,
                platformFundsConfirmed: _isPlatformFundsConfirmed(c)
                    ? _platformFundsRemitted(c)
                    : 0.0,
              );
            }

            final soldeAReverser = _clampMoney(
              totalNetAReverser - totalNetDejaRemis,
            );
            final reconciliationSummaries =
                summariesByPartenaire.values
                    .map((summary) => summary.build())
                    .toList()
                  ..sort((a, b) => b.remainingNet.compareTo(a.remainingNet));

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SingleChildScrollView(
                  padding: EdgeInsets.all(_isWide ? 32 : 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPartenaireSelector(partenaires),
                      const SizedBox(height: 12),
                      _PeriodSelector(
                        value: _period,
                        onChanged: (p) => setState(() => _period = p),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Résumé plateforme',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                    childAspectRatio: 1.5,
                    children: [
                      _FinanceCard(
                        title: 'Total collecté',
                        amount: totalCollecte,
                        icon: Icons.account_balance_wallet,
                        color: AppColors.primary,
                      ),
                      _FinanceCard(
                        title: 'Livraisons',
                        amount: livrees.length.toDouble(),
                        icon: Icons.check_circle,
                        color: AppColors.livree,
                        isCurrency: false,
                        suffix: ' cmd',
                      ),
                      _FinanceCard(
                        title: 'Espèces',
                        amount: especes,
                        icon: Icons.payments,
                        color: Colors.teal,
                      ),
                      _FinanceCard(
                        title: 'Wave',
                        amount: wave,
                        icon: Icons.waves,
                        color: Colors.indigo,
                      ),
                      _FinanceCard(
                        title: 'Commission livreurs',
                        amount: totalCommissionLivreurs,
                        icon: Icons.percent,
                        color: Colors.deepOrange,
                      ),
                      _FinanceCard(
                        title: 'Fonds remis plateforme',
                        amount: totalFundsRemittedToPlatform,
                        icon: Icons.account_balance,
                        color: Colors.blue,
                      ),
                      _FinanceCard(
                        title: 'Confirmes plateforme',
                        amount: totalFundsConfirmedByPlatform,
                        icon: Icons.verified,
                        color: Colors.blueGrey,
                      ),
                      _FinanceCard(
                        title: 'Deja verse partenaire',
                        amount: totalNetDejaRemis,
                        icon: Icons.handshake_outlined,
                        color: AppColors.success,
                      ),
                      _FinanceCard(
                        title: 'Reste a reverser',
                        amount: soldeAReverser,
                        icon: Icons.pending_actions,
                        color: AppColors.warning,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _buildPartnerReconciliationSection(reconciliationSummaries),
                  const SizedBox(height: 24),
                  Text(
                    'Détail des commandes livrées (${livrees.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (livrees.isEmpty)
                    const EmptyStateWidget(
                      icon: Icons.receipt_long_outlined,
                      title: 'Aucune livraison',
                      subtitle: 'Aucune commande livrée sur cette période.',
                    )
                  else
                    _CommandeListView(livrees: livrees),
                  const SizedBox(height: 24),
                  _buildLivreurRevenueSection(livrees),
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

  Widget _buildLivreurRevenueSection(List<Commande> livrees) {
    final Map<String, double> grossByLivreur = {};
    final Map<String, int> countByLivreur = {};
    for (final c in livrees) {
      if (c.livreurId != null && c.deliveryFee > 0) {
        grossByLivreur[c.livreurId!] =
            (grossByLivreur[c.livreurId!] ?? 0) + c.deliveryFee;
        countByLivreur[c.livreurId!] = (countByLivreur[c.livreurId!] ?? 0) + 1;
      }
    }
    if (grossByLivreur.isEmpty) return const SizedBox.shrink();

    return StreamBuilder<List<AppUser>>(
      stream: UserService().getUsersByRole(UserRole.livreur),
      builder: (context, snap) {
        final users = snap.data ?? [];
        final userMap = {for (final u in users) u.id: u.displayName};

        // Sort by revenue descending
        final entries = grossByLivreur.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Revenus livreurs (net 90%)',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ...entries.map((e) {
              final name =
                  userMap[e.key] ?? 'Livreur …${e.key.substring(0, 6)}';
              final count = countByLivreur[e.key] ?? 0;
              final commission = _livreurCommission(e.value);
              final netLivreur = _livreurNet(e.value);
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Colors.blue.shade100,
                    child: Icon(
                      Icons.delivery_dining,
                      color: Colors.blue.shade700,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '$count livraison${count > 1 ? 's' : ''} · Commission ELP ${formatCurrency(commission)}',
                  ),
                  trailing: Text(
                    formatCurrency(netLivreur),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Colors.blue.shade700,
                    ),
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _buildPartnerReconciliationSection(
    List<_PartnerReconciliationSummary> summaries,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Tableau de reversement partenaires',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          'Touchez une ligne pour ouvrir le detail d\'un partenaire.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: Colors.grey[700]),
        ),
        const SizedBox(height: 12),
        if (summaries.isEmpty)
          const EmptyStateWidget(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Aucun reversement',
            subtitle: 'Aucune livraison livree sur cette periode.',
          )
        else
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 20,
                columns: const [
                  DataColumn(label: Text('Partenaire')),
                  DataColumn(label: Text('Livr.')),
                  DataColumn(label: Text('Collecte'), numeric: true),
                  DataColumn(label: Text('Remis plateforme'), numeric: true),
                  DataColumn(label: Text('Confirme plateforme'), numeric: true),
                  DataColumn(label: Text('Net'), numeric: true),
                  DataColumn(label: Text('Verse partenaire'), numeric: true),
                  DataColumn(label: Text('Reste'), numeric: true),
                  DataColumn(label: Text('Statut')),
                ],
                rows: List.generate(summaries.length, (index) {
                  final summary = summaries[index];
                  return DataRow.byIndex(
                    index: index,
                    selected: _selectedPartenaireId == summary.partenaireId,
                    onSelectChanged: (_) {
                      setState(
                        () => _selectedPartenaireId = summary.partenaireId,
                      );
                    },
                    cells: [
                      DataCell(
                        SizedBox(
                          width: 180,
                          child: Text(
                            summary.partenaireName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      DataCell(Text(summary.deliveredCount.toString())),
                      DataCell(Text(formatCurrency(summary.totalCollected))),
                      DataCell(
                        Text(formatCurrency(summary.platformFundsRemitted)),
                      ),
                      DataCell(
                        Text(formatCurrency(summary.platformFundsConfirmed)),
                      ),
                      DataCell(Text(formatCurrency(summary.netPayable))),
                      DataCell(Text(formatCurrency(summary.remittedNet))),
                      DataCell(
                        Text(
                          formatCurrency(summary.remainingNet),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: summary.remainingNet > 0
                                ? AppColors.warning
                                : AppColors.success,
                          ),
                        ),
                      ),
                      DataCell(
                        _SettlementBadge(
                          remainingNet: summary.remainingNet,
                          platformFundsRemitted: summary.platformFundsRemitted,
                          platformFundsConfirmed:
                              summary.platformFundsConfirmed,
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPartenaireSelector(List<Partenaire> partenaires) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: DropdownButtonFormField<String?>(
        isExpanded: true,
        value: _selectedPartenaireId,
        decoration: const InputDecoration(
          labelText: 'Partenaire',
          prefixIcon: Icon(Icons.business),
          isDense: true,
        ),
        items: [
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('Tous les partenaires'),
          ),
          ...partenaires.map(
            (p) => DropdownMenuItem<String?>(value: p.id, child: Text(p.name)),
          ),
        ],
        onChanged: (v) => setState(() => _selectedPartenaireId = v),
      ),
    );
  }

  DateTime _financeDate(Commande commande) =>
      commande.deliveredAt ?? commande.createdAt;

  List<Commande> _extractDeliveredForPeriod(List<Commande> all) {
    final livrees =
        _applyPeriod(
            all,
          ).where((c) => c.status == CommandeStatus.livree).toList()
          ..sort((a, b) => _financeDate(b).compareTo(_financeDate(a)));
    return livrees;
  }

  _CommandeFinanceBreakdown _buildCommandeFinanceBreakdown(
    Commande commande,
    Partenaire? partenaire,
  ) {
    final recettesBrutes = commande.price * commande.quantity;
    final deliveryFeePartenaire =
        commande.deliveryFeeChargedTo == DeliveryFeeChargedTo.partenaire
        ? commande.deliveryFee
        : 0.0;
    final shippingFeePartenaire =
        commande.shippingFeeChargedTo == DeliveryFeeChargedTo.partenaire
        ? commande.shippingFee
        : 0.0;
    final fraisStockage = (partenaire?.fraisStockageActif ?? false)
        ? recettesBrutes * ((partenaire?.fraisStockagePourcentage ?? 0.0) / 100)
        : 0.0;
    final netPartenaire = _clampMoney(
      recettesBrutes -
          fraisStockage -
          deliveryFeePartenaire -
          shippingFeePartenaire,
    );

    return _CommandeFinanceBreakdown(
      recettesBrutes: recettesBrutes,
      fraisStockage: fraisStockage,
      deliveryFeePartenaire: deliveryFeePartenaire,
      shippingFeePartenaire: shippingFeePartenaire,
      netPartenaire: netPartenaire,
    );
  }

  double _clampMoney(double value) => value < 0 ? 0 : value;

  double _livreurCommission(double grossDeliveryFees) =>
      grossDeliveryFees * _livreurCommissionRate;

  double _livreurNet(double grossDeliveryFees) =>
      grossDeliveryFees - _livreurCommission(grossDeliveryFees);

  double _platformFundsRemitted(Commande commande) {
    final livreurShare = _livreurNet(commande.deliveryFee);
    return _clampMoney(commande.totalAmount - livreurShare);
  }

  bool _isPlatformFundsConfirmed(Commande commande) =>
      commande.platformFundsConfirmedAt != null;

  bool _isPartnerSettlementDone(Commande commande) =>
      commande.partnerSettlementAt != null ||
      commande.paymentStatus == PaymentStatus.remis;

  bool _isEligibleForGroupedPartnerSettlement(Commande commande) {
    final alreadySettled =
        (commande.partnerSettlementId?.isNotEmpty ?? false) ||
        commande.partnerSettlementAt != null ||
        commande.paymentStatus == PaymentStatus.remis;

    return commande.status == CommandeStatus.livree &&
        _isPlatformFundsConfirmed(commande) &&
        !alreadySettled;
  }

  List<PartnerSettlement> _filterSettlementsForPeriod(
    List<PartnerSettlement> settlements,
  ) {
    if (_period == _PeriodFilter.all) {
      return settlements;
    }
    final bounds = _currentPeriodBounds();
    return settlements.where((settlement) {
      return !settlement.periodEndAt.isBefore(bounds.start) &&
          !settlement.periodStartAt.isAfter(bounds.end);
    }).toList();
  }

  _PeriodBounds _currentPeriodBounds() {
    final now = DateTime.now();
    switch (_period) {
      case _PeriodFilter.day:
        final start = DateTime(now.year, now.month, now.day);
        final end = start
            .add(const Duration(days: 1))
            .subtract(const Duration(milliseconds: 1));
        return _PeriodBounds(start: start, end: end);
      case _PeriodFilter.week:
        final start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 7));
        return _PeriodBounds(start: start, end: now);
      case _PeriodFilter.month:
        final start = DateTime(now.year, now.month, 1);
        final end = DateTime(
          now.month == 12 ? now.year + 1 : now.year,
          now.month == 12 ? 1 : now.month + 1,
          1,
        ).subtract(const Duration(milliseconds: 1));
        return _PeriodBounds(start: start, end: end);
      case _PeriodFilter.all:
        return _PeriodBounds(
          start: DateTime(2000, 1, 1),
          end: DateTime(2100, 1, 1),
        );
    }
  }

  Future<void> _createGroupedPartnerSettlement({
    required Partenaire partenaire,
    required List<Commande> eligibleCommandes,
    required double eligibleTotalRecettes,
    required double eligibleTotalShippingFees,
    required double eligibleTotalStorageFees,
    required double eligibleNetAmount,
  }) async {
    if (eligibleCommandes.isEmpty || eligibleNetAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aucune commande prête pour un versement groupé.'),
        ),
      );
      return;
    }

    final appState = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final userId = appState.userId;
    if (userId.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Utilisateur introuvable.')),
      );
      return;
    }

    final pickedFile = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1800,
    );
    if (pickedFile == null) return;

    final Uint8List proofBytes = await pickedFile.readAsBytes();
    if (!mounted) return;

    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text('Confirmer le versement groupé'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${eligibleCommandes.length} commande(s) seront marquées comme versées à ${partenaire.name}.',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Montant net : ${formatCurrency(eligibleNetAmount)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Recettes ${formatCurrency(eligibleTotalRecettes)} · Expédition ${formatCurrency(eligibleTotalShippingFees)} · Stockage ${formatCurrency(eligibleTotalStorageFees)}',
                      style: Theme.of(dialogContext).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        proofBytes,
                        height: 220,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Valider'),
                ),
              ],
            );
          },
        ) ??
        false;

    if (!confirmed) return;

    messenger.showSnackBar(
      const SnackBar(content: Text('Envoi de la preuve en cours...')),
    );

    String proofPhotoUrl;
    try {
      proofPhotoUrl = await StorageService.uploadImage(
        proofBytes,
        fileName: pickedFile.name,
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Impossible de téléverser la preuve: $e')),
      );
      return;
    }

    final bounds = _currentPeriodBounds();

    await _partnerSettlementService.createPartnerSettlement(
      partenaireId: partenaire.id,
      partenaireName: partenaire.name,
      createdBy: userId,
      periodFilter: _period.name,
      periodStartAt: bounds.start,
      periodEndAt: bounds.end,
      commandeIds: eligibleCommandes.map((commande) => commande.id).toList(),
      deliveredCount: eligibleCommandes.length,
      totalRecettes: eligibleTotalRecettes,
      totalShippingFees: eligibleTotalShippingFees,
      totalStorageFees: eligibleTotalStorageFees,
      netAmount: eligibleNetAmount,
      proofPhotoUrl: proofPhotoUrl,
    );

    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Versement groupé enregistré pour ${partenaire.name} (${formatCurrency(eligibleNetAmount)}).',
        ),
      ),
    );
  }

  Widget _buildPartnerSettlementWorkflowSection({
    required Partenaire? partenaire,
    required List<PartnerSettlement> settlements,
    required List<Commande> eligibleCommandes,
    required double eligibleTotalRecettes,
    required double eligibleTotalShippingFees,
    required double eligibleTotalStorageFees,
    required double eligibleNetAmount,
    required bool isAdminViewer,
  }) {
    final hasEligible = eligibleCommandes.isNotEmpty && eligibleNetAmount > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isAdminViewer ? 'Versements groupés partenaire' : 'Versements reçus',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        if (isAdminViewer)
          Card(
            color: hasEligible ? Colors.green.shade50 : Colors.grey.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        backgroundColor: hasEligible
                            ? Colors.green.shade100
                            : Colors.grey.shade200,
                        child: Icon(
                          Icons.account_balance_wallet_outlined,
                          color: hasEligible
                              ? Colors.green.shade700
                              : Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Versement ${_period.label.toLowerCase()}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              hasEligible
                                  ? '${eligibleCommandes.length} commande(s) confirmée(s) prêtes pour reversement.'
                                  : 'Aucune commande confirmée disponible pour un versement groupé sur cette période.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (hasEligible) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Net à verser ${formatCurrency(eligibleNetAmount)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Colors.green.shade800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Recettes ${formatCurrency(eligibleTotalRecettes)} · Expédition ${formatCurrency(eligibleTotalShippingFees)} · Stockage ${formatCurrency(eligibleTotalStorageFees)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: hasEligible && partenaire != null
                          ? () => _createGroupedPartnerSettlement(
                              partenaire: partenaire,
                              eligibleCommandes: eligibleCommandes,
                              eligibleTotalRecettes: eligibleTotalRecettes,
                              eligibleTotalShippingFees:
                                  eligibleTotalShippingFees,
                              eligibleTotalStorageFees:
                                  eligibleTotalStorageFees,
                              eligibleNetAmount: eligibleNetAmount,
                            )
                          : null,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Joindre preuve et marquer versé'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (isAdminViewer) const SizedBox(height: 16),
        if (settlements.isEmpty)
          EmptyStateWidget(
            icon: Icons.receipt_long_outlined,
            title: isAdminViewer
                ? 'Aucun versement groupé'
                : 'Aucun versement reçu',
            subtitle: isAdminViewer
                ? 'Les versements groupés validés apparaîtront ici.'
                : 'Les preuves de versement validées apparaîtront ici.',
          )
        else
          Column(
            children: settlements
                .map(
                  (settlement) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildPartnerSettlementCard(
                      settlement,
                      isAdminViewer: isAdminViewer,
                    ),
                  ),
                )
                .toList(),
          ),
      ],
    );
  }

  Widget _buildPartnerSettlementCard(
    PartnerSettlement settlement, {
    required bool isAdminViewer,
  }) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PartnerSettlementDetailScreen(
              settlementId: settlement.id,
              preloadedSettlement: settlement,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.green.shade100,
                    child: Icon(
                      Icons.verified_outlined,
                      color: Colors.green.shade700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isAdminViewer
                              ? settlement.partenaireName
                              : 'Versement du ${formatDate(settlement.createdAt)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatSettlementPeriod(settlement),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        formatCurrency(settlement.netAmount),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: Colors.green.shade800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${settlement.deliveredCount} cmd',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ],
              ),
              if (isAdminViewer) ...[
                const SizedBox(height: 12),
                Text(
                  'Recettes ${formatCurrency(settlement.totalRecettes)} · Expédition ${formatCurrency(settlement.totalShippingFees)} · Stockage ${formatCurrency(settlement.totalStorageFees)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (settlement.proofPhotoUrl.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Preuve de versement',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: CachedNetworkImage(
                      imageUrl: settlement.proofPhotoUrl,
                      fit: BoxFit.cover,
                      placeholder: (context, imageUrl) => Container(
                        color: Colors.grey.shade100,
                        alignment: Alignment.center,
                        child: const CircularProgressIndicator(),
                      ),
                      errorWidget: (context, imageUrl, error) => Container(
                        color: Colors.grey.shade100,
                        alignment: Alignment.center,
                        child: const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PartnerSettlementDetailScreen(
                        settlementId: settlement.id,
                        preloadedSettlement: settlement,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Voir le détail'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatSettlementPeriod(PartnerSettlement settlement) {
    final sameDay =
        settlement.periodStartAt.year == settlement.periodEndAt.year &&
        settlement.periodStartAt.month == settlement.periodEndAt.month &&
        settlement.periodStartAt.day == settlement.periodEndAt.day;
    if (sameDay) {
      return 'Période ${formatDate(settlement.periodStartAt)}';
    }
    return 'Période du ${formatDate(settlement.periodStartAt)} au ${formatDate(settlement.periodEndAt)}';
  }

  List<Commande> _applyPeriod(List<Commande> all) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_period) {
      case _PeriodFilter.day:
        return all.where((c) => _financeDate(c).isAfter(today)).toList();
      case _PeriodFilter.week:
        return all
            .where(
              (c) => _financeDate(
                c,
              ).isAfter(today.subtract(const Duration(days: 7))),
            )
            .toList();
      case _PeriodFilter.month:
        return all
            .where(
              (c) =>
                  _financeDate(c).year == now.year &&
                  _financeDate(c).month == now.month,
            )
            .toList();
      case _PeriodFilter.all:
        return all;
    }
  }
}

// ── Widgets internes ──────────────────────────────────────────────────────────

enum _PeriodFilter { day, week, month, all }

class _PeriodBounds {
  const _PeriodBounds({required this.start, required this.end});

  final DateTime start;
  final DateTime end;
}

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

class _PeriodSelector extends StatelessWidget {
  final _PeriodFilter value;
  final ValueChanged<_PeriodFilter> onChanged;

  const _PeriodSelector({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _PeriodFilter.values.map((p) {
          final selected = p == value;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: Text(p.label),
              selected: selected,
              onSelected: (_) => onChanged(p),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _CommandeFinanceBreakdown {
  const _CommandeFinanceBreakdown({
    required this.recettesBrutes,
    required this.fraisStockage,
    required this.deliveryFeePartenaire,
    required this.shippingFeePartenaire,
    required this.netPartenaire,
  });

  final double recettesBrutes;
  final double fraisStockage;
  final double deliveryFeePartenaire;
  final double shippingFeePartenaire;
  final double netPartenaire;
}

class _PartnerReconciliationAccumulator {
  _PartnerReconciliationAccumulator({
    required this.partenaireId,
    required this.partenaireName,
  });

  final String partenaireId;
  final String partenaireName;

  int deliveredCount = 0;
  double totalCollected = 0;
  double platformFundsRemitted = 0;
  double platformFundsConfirmed = 0;
  double netPayable = 0;
  double remittedNet = 0;

  void add(
    Commande commande,
    _CommandeFinanceBreakdown breakdown, {
    required double platformFundsRemitted,
    required double platformFundsConfirmed,
  }) {
    deliveredCount += 1;
    totalCollected += commande.totalAmount;
    this.platformFundsRemitted += platformFundsRemitted;
    this.platformFundsConfirmed += platformFundsConfirmed;
    netPayable += breakdown.netPartenaire;
    if (commande.partnerSettlementAt != null ||
        commande.paymentStatus == PaymentStatus.remis) {
      remittedNet += breakdown.netPartenaire;
    }
  }

  _PartnerReconciliationSummary build() {
    return _PartnerReconciliationSummary(
      partenaireId: partenaireId,
      partenaireName: partenaireName,
      deliveredCount: deliveredCount,
      totalCollected: totalCollected,
      platformFundsRemitted: platformFundsRemitted,
      platformFundsConfirmed: platformFundsConfirmed,
      netPayable: netPayable,
      remittedNet: remittedNet,
    );
  }
}

class _PartnerReconciliationSummary {
  const _PartnerReconciliationSummary({
    required this.partenaireId,
    required this.partenaireName,
    required this.deliveredCount,
    required this.totalCollected,
    required this.platformFundsRemitted,
    required this.platformFundsConfirmed,
    required this.netPayable,
    required this.remittedNet,
  });

  final String partenaireId;
  final String partenaireName;
  final int deliveredCount;
  final double totalCollected;
  final double platformFundsRemitted;
  final double platformFundsConfirmed;
  final double netPayable;
  final double remittedNet;

  double get remainingNet {
    final remaining = netPayable - remittedNet;
    return remaining < 0 ? 0 : remaining;
  }
}

class _SettlementBadge extends StatelessWidget {
  const _SettlementBadge({
    required this.remainingNet,
    required this.platformFundsRemitted,
    required this.platformFundsConfirmed,
  });

  final double remainingNet;
  final double platformFundsRemitted;
  final double platformFundsConfirmed;

  @override
  Widget build(BuildContext context) {
    final settled = remainingNet <= 0;
    final awaitingConfirmation =
        !settled && platformFundsRemitted > 0 && platformFundsConfirmed <= 0;
    final readyToSettle = !settled && platformFundsConfirmed > 0;
    final color = settled
        ? AppColors.success
        : awaitingConfirmation
        ? Colors.blueGrey
        : readyToSettle
        ? AppColors.warning
        : Colors.grey;
    final label = settled
        ? 'Solde'
        : awaitingConfirmation
        ? 'A confirmer'
        : readyToSettle
        ? 'A verser'
        : 'En attente';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _FinanceCard extends StatelessWidget {
  final String title;
  final double amount;
  final IconData icon;
  final Color color;
  final bool isCurrency;
  final String suffix;

  const _FinanceCard({
    required this.title,
    required this.amount,
    required this.icon,
    required this.color,
    this.isCurrency = true,
    this.suffix = '',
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
                Icon(icon, color: color, size: 20),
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
              isCurrency ? formatCurrency(amount) : '${amount.toInt()}$suffix',
              style: TextStyle(
                fontSize: 16,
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

class _CommandeListView extends StatelessWidget {
  final List<Commande> livrees;
  const _CommandeListView({required this.livrees});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: livrees.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final c = livrees[i];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: ProductThumbnail(
            productId: c.produitId,
            photoUrl: c.produitPhotoUrl,
            size: 44,
          ),
          title: Text(
            c.client.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${c.produitNom} · ${formatDate(c.deliveredAt ?? c.createdAt)}',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatCurrency(c.totalAmount),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              _PaymentChip(c.paymentStatus),
            ],
          ),
        );
      },
    );
  }
}

class _PaymentChip extends StatelessWidget {
  final PaymentStatus status;

  const _PaymentChip(this.status);

  @override
  Widget build(BuildContext context) {
    Color color;
    switch (status) {
      case PaymentStatus.payeEspeces:
      case PaymentStatus.payeWave:
        color = AppColors.paye;
      case PaymentStatus.remis:
        color = AppColors.remis;
      default:
        color = AppColors.warning;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(status.label, style: TextStyle(fontSize: 10, color: color)),
    );
  }
}
