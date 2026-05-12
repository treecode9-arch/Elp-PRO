import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/commande.dart';
import '../../models/enums.dart';
import '../../models/partner_settlement.dart';
import '../../providers/app_state.dart';
import '../../services/commande_service.dart';
import '../../services/partner_settlement_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

class PartnerSettlementDetailScreen extends StatelessWidget {
  /// Charge le versement en temps réel depuis Firestore pour garantir
  /// la fraîcheur des données. Seul l'identifiant est requis en entrée.
  final String settlementId;

  /// Optionnel : permet d'afficher la preuve de versement via galerie
  /// avant même que Firestore renvoie le document (surtout utile a
  /// l'ouverture depuis la liste "finances").
  final PartnerSettlement? preloadedSettlement;

  const PartnerSettlementDetailScreen({
    super.key,
    required this.settlementId,
    this.preloadedSettlement,
  });

  @override
  Widget build(BuildContext context) {
    final appState = context.read<AppState>();
    final isAdmin = appState.userRole == UserRole.admin;
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      appBar: isWide ? null : AppBar(title: const Text('Détail du versement')),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(context),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: StreamBuilder<PartnerSettlement?>(
        stream: PartnerSettlementService().streamSettlementById(settlementId),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting &&
              snap.data == null &&
              preloadedSettlement == null) {
            return const LoadingWidget();
          }
          final settlement = snap.data ?? preloadedSettlement;
          if (settlement == null) {
            return const EmptyStateWidget(
              icon: Icons.receipt_long_outlined,
              title: 'Versement introuvable',
              subtitle: 'Ce versement a peut-être été supprimé.',
            );
          }

          return _SettlementBody(settlement: settlement, isAdmin: isAdmin);
        },
              ),
            ),
          ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopHeader(BuildContext context) {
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
            'Détail du versement',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
          ),
        ],
      ),
    );
  }
}

// ── Corps principal ───────────────────────────────────────────────────────────

class _SettlementBody extends StatelessWidget {
  const _SettlementBody({required this.settlement, required this.isAdmin});

  final PartnerSettlement settlement;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;
    return SingleChildScrollView(
      padding: EdgeInsets.all(isWide ? 32 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Carte récapitulative ───────────────────────────────
          _buildSummaryCard(context),
          const SizedBox(height: 20),

          // ── Preuve de versement ───────────────────────────────
          if (settlement.proofPhotoUrl.isNotEmpty) ...[
            _SectionTitle('Preuve de versement'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CachedNetworkImage(
                    imageUrl: settlement.proofPhotoUrl,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      height: 200,
                      color: Colors.grey.shade100,
                      alignment: Alignment.center,
                      child: const CircularProgressIndicator(),
                    ),
                    errorWidget: (context, url, error) => Container(
                      height: 200,
                      color: Colors.grey.shade100,
                      alignment: Alignment.center,
                      child: const Icon(Icons.broken_image_outlined, size: 48),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],

          // ── Détail financier (admin seulement) ─────────────────
          if (isAdmin) ...[
            _SectionTitle('Détail financier'),
            _buildFinanceDetailCard(context),
            const SizedBox(height: 20),
          ],

          // ── Commandes incluses ────────────────────────────────
          _SectionTitle('Commandes incluses (${settlement.deliveredCount})'),
          _buildCommandeList(context),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context) {
    final sameDay =
        settlement.periodStartAt.year == settlement.periodEndAt.year &&
        settlement.periodStartAt.month == settlement.periodEndAt.month &&
        settlement.periodStartAt.day == settlement.periodEndAt.day;
    final periodLabel = sameDay
        ? formatDate(settlement.periodStartAt)
        : '${formatDate(settlement.periodStartAt)} – ${formatDate(settlement.periodEndAt)}';

    return Card(
      color: Colors.green.shade50,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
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
                  child: Text(
                    isAdmin ? settlement.partenaireName : 'Versement confirmé',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              formatCurrency(settlement.netAmount),
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Colors.green.shade800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${settlement.deliveredCount} commande(s) · Période $periodLabel',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Versement du ${formatDate(settlement.createdAt)}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinanceDetailCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DetailRow(
              label: 'Recettes brutes',
              value: formatCurrency(settlement.totalRecettes),
            ),
            if (settlement.totalShippingFees > 0)
              _DetailRow(
                label: 'Frais d\'expédition partenaire',
                value: '− ${formatCurrency(settlement.totalShippingFees)}',
                valueColor: Colors.red.shade700,
              ),
            if (settlement.totalStorageFees > 0)
              _DetailRow(
                label: 'Frais de stockage',
                value: '− ${formatCurrency(settlement.totalStorageFees)}',
                valueColor: Colors.red.shade700,
              ),
            const Divider(height: 24),
            _DetailRow(
              label: 'Net versé',
              value: formatCurrency(settlement.netAmount),
              isBold: true,
              valueColor: Colors.green.shade700,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommandeList(BuildContext context) {
    if (settlement.commandeIds.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.inbox_outlined,
        title: 'Aucune commande',
        subtitle: 'Ce lot ne contient aucune commande.',
      );
    }

    return StreamBuilder<List<Commande>>(
      stream: CommandeService().getAllCommandesForFinances().map(
        (all) =>
            all.where((c) => settlement.commandeIds.contains(c.id)).toList(),
      ),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const LoadingWidget();
        }
        final commandes = snap.data ?? [];

        if (commandes.isEmpty) {
          return const EmptyStateWidget(
            icon: Icons.receipt_long_outlined,
            title: 'Commandes introuvables',
            subtitle: 'Les commandes de ce lot sont indisponibles.',
          );
        }

        return Card(
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: commandes.length,
            separatorBuilder: (_, separator) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final c = commandes[i];
              return _CommandeRow(commande: c, isAdmin: isAdmin);
            },
          ),
        );
      },
    );
  }
}

// ── Widgets locaux ────────────────────────────────────────────────────────────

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

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;

  const _DetailRow({
    required this.label,
    required this.value,
    this.isBold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(label, style: TextStyle(color: Colors.grey[700])),
          ),
          Expanded(
            flex: 4,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CommandeRow extends StatelessWidget {
  final Commande commande;
  final bool isAdmin;
  const _CommandeRow({required this.commande, required this.isAdmin});

  @override
  Widget build(BuildContext context) {
    final recettes = commande.price * commande.quantity;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      title: Text(
        commande.client.name,
        style: const TextStyle(fontWeight: FontWeight.w500),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${commande.produitNom} · ${formatDate(commande.deliveredAt ?? commande.createdAt)}',
        style: const TextStyle(fontSize: 12),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatCurrency(recettes),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          _PaymentChip(commande.paymentStatus),
        ],
      ),
    );
  }
}

class _PaymentChip extends StatelessWidget {
  final PaymentStatus status;
  const _PaymentChip(this.status);

  @override
  Widget build(BuildContext context) {
    final color = getPaymentStatusColor(status);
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
