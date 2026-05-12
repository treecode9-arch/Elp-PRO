import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/app_state.dart';
import '../../services/commande_service.dart';
import '../../services/storage_service.dart';
import '../../services/partner_settlement_service.dart';
import '../../services/user_service.dart';
import '../../models/commande.dart';
import '../../models/partner_settlement.dart';
import '../../models/user.dart';
import '../../models/enums.dart';
import '../../widgets/common_widgets.dart';
import '../../utils/helpers.dart';
import '../../config/app_constants.dart';
import '../../services/app_state_restoration_service.dart';
import 'edit_commande_screen.dart';
import 'partner_settlement_detail_screen.dart';

class CommandeDetailScreen extends StatefulWidget {
  final Commande commande;
  static const double _livreurCommissionRate = 0.10;

  const CommandeDetailScreen({super.key, required this.commande});

  @override
  State<CommandeDetailScreen> createState() => _CommandeDetailScreenState();
}

class _CommandeDetailScreenState extends State<CommandeDetailScreen> {
  final PartnerSettlementService _partnerSettlementService = PartnerSettlementService();
  Commande get commande => widget.commande;

  @override
  void initState() {
    super.initState();
    AppStateRestorationService().saveLastCommandeId(commande.id);
  }

  @override
  void dispose() {
    AppStateRestorationService().saveLastCommandeId(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.read<AppState>();
    final isLivreur = appState.userRole == UserRole.livreur;
    final isAdmin = appState.userRole == UserRole.admin;
    final isPartenaire = appState.userRole == UserRole.partenaire;
    final isGestionnaireStock = appState.userRole == UserRole.gestionnaireStock;
    final isCloseuse = appState.userRole == UserRole.closeuse;
    final isSecretaire = appState.userRole == UserRole.secretaire;

    // Modification autorisée : admin sur tout (y compris livrée), autres rôles sur enAttente
    // + closeuse peut modifier quand un problème non-escaladé est signalé
    // (canEdit est recalculé avec les données live dans le StreamBuilder ci-dessous)

    final isWide = MediaQuery.of(context).size.width >= 900;

    return StreamBuilder<Commande?>(
      stream: CommandeService().streamCommandeById(commande.id),
      builder: (context, liveSnap) {
        final liveCommande = liveSnap.data ?? commande;

        // Recalculate canEdit with live data
        final liveCanEdit =
            isAdmin ||
            (liveCommande.status == CommandeStatus.enAttente &&
                (isPartenaire ||
                    isSecretaire ||
                    (isCloseuse && liveCommande.closeuseId == appState.userId))) ||
            (isCloseuse &&
                liveCommande.closeuseId == appState.userId &&
                liveCommande.hasIssue &&
                !liveCommande.issueEscalatedToAdmin);

        return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isWide ? null : AppBar(
        title: const Text('Détail commande'),
        actions: [
          if (liveCanEdit)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Modifier',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EditCommandeScreen(commande: liveCommande),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(context, liveCanEdit, liveCommande),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status
            Center(child: StatusBadge(status: liveCommande.status)),
            const SizedBox(height: 20),

            // Client info
            _SectionTitle('Informations client'),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DetailRow('Nom', liveCommande.client.name),
                    _DetailRow('Téléphone', liveCommande.client.phone),
                    if (liveCommande.client.phoneSecondary != null)
                      _DetailRow(
                        'Tél. secondaire',
                        liveCommande.client.phoneSecondary!,
                      ),
                    _DetailRow('Adresse', liveCommande.client.address),
                    if (liveCommande.client.landmark != null)
                      _DetailRow('Repère', liveCommande.client.landmark!),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Product info
            _SectionTitle('Commande'),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (liveCommande.closeuseNom != null && liveCommande.closeuseNom!.isNotEmpty)
                      _DetailRow('Closeuse', liveCommande.closeuseNom!),
                    _DetailRow('Produit', liveCommande.produitNom),
                    _DetailRow('Quantité', '${liveCommande.quantity}'),
                    _DetailRow('Prix', formatCurrency(liveCommande.price)),
                    if (!isPartenaire)
                      _DetailRow(
                        "Frais d'expédition",
                        '${formatCurrency(liveCommande.shippingFee)} (${liveCommande.shippingFeeChargedTo.label})',
                      ),
                    if (!isPartenaire)
                      _DetailRow(
                        'Frais livraison',
                        '${formatCurrency(liveCommande.deliveryFee)} (${liveCommande.deliveryFeeChargedTo.label})',
                      ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Divider(height: 0.5, thickness: 0.5),
                    ),
                    _DetailRow(
                      'Total',
                      formatCurrency(liveCommande.totalAmount),
                      isBold: true,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            StreamBuilder<Commande?>(
              stream: CommandeService().streamCommandeById(commande.id),
              builder: (context, commandeSnapshot) {
                final currentCommande = commandeSnapshot.data ?? commande;
                if (currentCommande.livreurId == null) {
                  return const SizedBox.shrink();
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionTitle('Livreur'),
                    const SizedBox(height: 8),
                    StreamBuilder<AppUser?>(
                      stream: UserService().streamUserByRole(
                        currentCommande.livreurId!,
                        UserRole.livreur,
                      ),
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting &&
                            !snap.hasData) {
                          return Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.all(16),
                            child: const Center(child: CircularProgressIndicator()),
                          );
                        }

                        if (snap.hasError) {
                          return Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Icon(Icons.error_outline, color: AppColors.error),
                                const SizedBox(width: 10),
                                const Expanded(child: Text('Erreur de chargement du livreur')),
                              ],
                            ),
                          );
                        }

                        final livreur = snap.data;
                        if (livreur == null) {
                          return Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                Icon(Icons.person_outline, color: AppColors.quaternaryLabel),
                                const SizedBox(width: 10),
                                const Expanded(child: Text('Informations du livreur indisponibles')),
                              ],
                            ),
                          );
                        }
                        return Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                  image: livreur.photoUrl != null && livreur.photoUrl!.isNotEmpty
                                      ? DecorationImage(
                                          image: NetworkImage(livreur.photoUrl!),
                                          fit: BoxFit.cover,
                                        )
                                      : null,
                                ),
                                child: livreur.photoUrl == null || livreur.photoUrl!.isEmpty
                                    ? Center(
                                        child: Text(
                                          livreur.displayName.isNotEmpty
                                              ? livreur.displayName[0].toUpperCase()
                                              : '?',
                                          style: const TextStyle(
                                            color: AppColors.primary,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      livreur.displayName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                        fontSize: 16,
                                        letterSpacing: -0.41,
                                      ),
                                    ),
                                    if (!isPartenaire) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        livreur.phone,
                                        style: const TextStyle(
                                          color: AppColors.tertiaryLabel,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                  ],
                );
              },
            ),

            // Timeline
            _SectionTitle('Historique'),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TimelineItem(
                    'Créée',
                    formatDate(commande.createdAt),
                    Icons.add_circle_outline,
                    AppColors.primary,
                  ),
                  if (commande.takenAt != null)
                    _TimelineItem(
                      'Prise en charge',
                      formatDate(commande.takenAt!),
                      Icons.pan_tool_outlined,
                      AppColors.priseEnCharge,
                    ),
                  if (commande.deliveredAt != null)
                    _TimelineItem(
                      'Livrée',
                      formatDate(commande.deliveredAt!),
                      Icons.check_circle_outline,
                      AppColors.livree,
                    ),
                  if (commande.cancelledAt != null)
                    _TimelineItem(
                      'Annulée',
                      formatDate(commande.cancelledAt!),
                      Icons.cancel_outlined,
                      AppColors.annulee,
                    ),
                  if (commande.failureReason != null)
                    _TimelineItem(
                      'Échec: ${commande.failureReason!.label}',
                      commande.failureComment ?? '',
                      Icons.error_outline,
                      AppColors.tentativeEchouee,
                    ),
                  if (commande.scheduledRetryDate != null)
                    _TimelineItem(
                      'Reprogrammation',
                      formatDate(commande.scheduledRetryDate!),
                      Icons.event_repeat_outlined,
                      AppColors.primary,
                    ),
                  if (commande.warehouseReturnReceivedAt != null)
                    _TimelineItem(
                      'Retour reçu à l\'entrepôt',
                      formatDate(commande.warehouseReturnReceivedAt!),
                      Icons.assignment_turned_in_outlined,
                      AppColors.retournee,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Payment
            _SectionTitle('Paiement'),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                leading: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: getPaymentStatusColor(commande.paymentStatus).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.payment_outlined,
                    size: 16,
                    color: getPaymentStatusColor(commande.paymentStatus),
                  ),
                ),
                title: Text(commande.paymentStatus.label),
              ),
            ),
            const SizedBox(height: 20),

            if (!isPartenaire)
              StreamBuilder<Commande?>(
                stream: CommandeService().streamCommandeById(commande.id),
                builder: (context, snap) {
                  final currentCommande = snap.data ?? commande;
                  if (!_shouldShowPlatformRemittanceSection(currentCommande)) {
                    return const SizedBox.shrink();
                  }

                  final remitted =
                      currentCommande.fundsRemittedToPlatformAt != null;
                  final confirmed =
                      currentCommande.platformFundsConfirmedAt != null;
                  final amountToRemit = _platformRemittanceAmount(
                    currentCommande,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionTitle('Remise a la plateforme'),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _DetailRow(
                                'Montant a remettre',
                                formatCurrency(amountToRemit),
                                isBold: true,
                              ),
                              _DetailRow(
                                'Statut',
                                confirmed
                                    ? 'Reception confirmee par la plateforme'
                                    : remitted
                                    ? 'Fonds remis, en attente de confirmation'
                                    : 'En attente de remise',
                              ),
                              if (currentCommande.fundsRemittedToPlatformAt !=
                                  null)
                                _DetailRow(
                                  'Date de remise',
                                  formatDate(
                                    currentCommande.fundsRemittedToPlatformAt!,
                                  ),
                                ),
                              if (currentCommande.platformFundsConfirmedAt !=
                                  null)
                                _DetailRow(
                                  'Confirmation plateforme',
                                  formatDate(
                                    currentCommande.platformFundsConfirmedAt!,
                                  ),
                                ),
                              if (isAdmin &&
                                  _canAdminConfirmPlatformFunds(
                                    currentCommande,
                                  )) ...[
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: ElevatedButton.icon(
                                    onPressed: () =>
                                        _confirmFundsReceivedByPlatform(
                                          context,
                                        ),
                                    icon: const Icon(Icons.verified_user),
                                    label: const Text(
                                      'Confirmer la reception plateforme',
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primaryDark,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  );
                },
              ),

            if (isAdmin || isPartenaire)
              StreamBuilder<Commande?>(
                stream: CommandeService().streamCommandeById(commande.id),
                builder: (context, snap) {
                  final currentCommande = snap.data ?? commande;
                  if (!_shouldShowPartnerSettlementSection(currentCommande)) {
                    return const SizedBox.shrink();
                  }

                  return _buildPartnerSettlementSection(
                    context,
                    currentCommande,
                    isAdmin: isAdmin,
                    isPartenaire: isPartenaire,
                  );
                },
              ),

            StreamBuilder<Commande?>(
              stream: CommandeService().streamCommandeById(commande.id),
              builder: (context, snap) {
                final currentCommande = snap.data ?? commande;
                if (!currentCommande.hasIssue) return const SizedBox.shrink();
                
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionTitle('Problème signalé'),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.warning.withValues(alpha: 0.2)),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.report_problem_outlined,
                                color: AppColors.warning,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Problème signalé',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.warning,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            currentCommande.issueReport ?? '',
                            style: const TextStyle(fontSize: 14),
                          ),
                          if (currentCommande.issueImageUrl != null) ...[
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                currentCommande.issueImageUrl!,
                                height: 150,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ],
                          if (currentCommande.issueReportedAt != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Signalé le ${formatDate(currentCommande.issueReportedAt!)}',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.tertiaryLabel,
                              ),
                            ),
                          ],
                          if (currentCommande.issueEscalatedToAdmin) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.error.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.admin_panel_settings, size: 16, color: AppColors.error),
                                  SizedBox(width: 6),
                                  Text(
                                    'Escaladé à l\'admin',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.error),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          // Closeuse peut résoudre SEULEMENT si pas escaladé à l'admin
                          if (isCloseuse && !currentCommande.issueEscalatedToAdmin &&
                              currentCommande.closeuseId == appState.userId) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  try {
                                    await CommandeService().resolveIssue(
                                      commandeId: currentCommande.id,
                                      userId: appState.userId,
                                    );
                                    if (context.mounted) {
                                      showSnackBar(context, 'Problème marqué comme résolu');
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      showSnackBar(context, '$e', isError: true);
                                    }
                                  }
                                },
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Marquer comme résolu'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.success,
                                ),
                              ),
                            ),
                          ],
                          // Admin peut résoudre les issues escaladées
                          if (isAdmin && currentCommande.issueEscalatedToAdmin) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  try {
                                    await CommandeService().resolveIssue(
                                      commandeId: currentCommande.id,
                                      userId: appState.userId,
                                    );
                                    if (context.mounted) {
                                      showSnackBar(context, 'Problème résolu par l\'admin');
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      showSnackBar(context, '$e', isError: true);
                                    }
                                  }
                                },
                                icon: const Icon(Icons.check_circle_outline),
                                label: const Text('Résoudre (Admin)'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.success,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                );
              },
            ),

            if (commande.note != null && commande.note!.isNotEmpty) ...[
              _SectionTitle('Note'),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.all(16),
                child: Text(commande.note!),
              ),
              const SizedBox(height: 20),
            ],

            // Historique des modifications — visible uniquement par admin,
            // closeuse et gestionnaire de stock (pas pour partenaire ni livreur).
            if (isAdmin || isCloseuse || isGestionnaireStock)
              _ModificationHistorySection(commandeId: commande.id),

            if (isGestionnaireStock || isAdmin)
              StreamBuilder<Commande?>(
                stream: CommandeService().streamCommandeById(commande.id),
                builder: (context, snap) {
                  final currentCommande = snap.data ?? commande;
                  if (!_shouldShowWarehouseReturnReceiptSection(
                    currentCommande,
                  )) {
                    return const SizedBox.shrink();
                  }

                  return _buildWarehouseReturnReceiptSection(
                    context,
                    currentCommande,
                    canConfirm: isGestionnaireStock || isAdmin,
                  );
                },
              ),

            // Proof photo
            StreamBuilder<Commande?>(
              stream: CommandeService().streamCommandeById(commande.id),
              builder: (context, snap) {
                final currentCommande = snap.data ?? commande;
                final url = currentCommande.proofPhotoUrl;
                if (url == null) return const SizedBox.shrink();
                final proofTitle = _proofSectionTitle(currentCommande);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _SectionTitle(proofTitle),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: CachedNetworkImage(
                            imageUrl: url,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => const Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                            errorWidget: (_, _, _) => const Padding(
                              padding: EdgeInsets.all(24),
                              child: Icon(Icons.broken_image, size: 48),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                );
              },
            ),

            if (!isPartenaire)
              StreamBuilder<Commande?>(
                stream: CommandeService().streamCommandeById(commande.id),
                builder: (context, snap) {
                  final currentCommande = snap.data ?? commande;
                  final warehouseReturnProofUrl =
                      currentCommande.warehouseReturnProofPhotoUrl;
                  if (warehouseReturnProofUrl == null) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionTitle('Preuve de réception du retour'),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: CachedNetworkImage(
                              imageUrl: warehouseReturnProofUrl,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => const Padding(
                                padding: EdgeInsets.all(24),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                              errorWidget: (_, _, _) => const Padding(
                                padding: EdgeInsets.all(24),
                                child: Icon(Icons.broken_image, size: 48),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  );
                },
              ),

            if (!isPartenaire)
              StreamBuilder<Commande?>(
                stream: CommandeService().streamCommandeById(commande.id),
                builder: (context, snap) {
                  final url =
                      (snap.data ?? commande).platformRemittanceProofPhotoUrl;
                  if (url == null) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionTitle('Preuve de remise plateforme'),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: CachedNetworkImage(
                              imageUrl: url,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => const Padding(
                                padding: EdgeInsets.all(24),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                              errorWidget: (_, _, _) => const Padding(
                                padding: EdgeInsets.all(24),
                                child: Icon(Icons.broken_image, size: 48),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  );
                },
              ),

            // Actions for livreur
            if (isLivreur)
              StreamBuilder<Commande?>(
                stream: CommandeService().streamCommandeById(commande.id),
                builder: (context, snap) {
                  final currentCommande = snap.data ?? commande;
                  if (!_canLivreurAct(currentCommande) &&
                      !_canLivreurRemitFunds(currentCommande)) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    children: [
                      const SizedBox(height: 20),
                      _buildLivreurActions(context, currentCommande),
                    ],
                  );
                },
              ),

            // Annulation closeuse — seulement dans les 15 premières minutes
            if ((isCloseuse || isSecretaire) &&
                liveCommande.closeuseId == appState.userId &&
                liveCommande.status == CommandeStatus.enAttente) ...[
              const SizedBox(height: 20),
              Builder(
                builder: (context) {
                  final deadline = liveCommande.createdAt.add(
                    const Duration(minutes: 15),
                  );
                  final canCancel = DateTime.now().isBefore(deadline);
                  if (canCancel) {
                    return SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _cancelCommande(context),
                        icon: Icon(Icons.cancel_outlined, color: AppColors.error),
                        label: const Text(
                          'Annuler la commande',
                          style: TextStyle(color: AppColors.error),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: AppColors.error),
                        ),
                      ),
                    );
                  } else {
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.access_time_outlined,
                            color: AppColors.warning,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Délai d\'annulation dépassé (15 min). Contactez un administrateur.',
                              style: TextStyle(
                                color: AppColors.warning,
                                fontSize: 13,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                },
              ),
            ],

            // Cancel for admin
            if (isAdmin && liveCommande.status != CommandeStatus.annulee) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _cancelCommande(context),
                  icon: Icon(Icons.cancel_outlined, color: AppColors.error),
                  label: const Text(
                    'Annuler la commande',
                    style: TextStyle(color: AppColors.error),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppColors.error),
                  ),
                ),
              ),
            ],

            // Permanent delete for admin (any status)
            if (isAdmin) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _deleteCommandePermanently(context, liveCommande),
                  icon: const Icon(Icons.delete_forever_outlined),
                  label: const Text('Supprimer définitivement'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.error,
                    foregroundColor: Colors.white,
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ],
        ),
              ),
            ),
          ),
          ),
        ],
      ),
    );  // Scaffold
      },
    );  // StreamBuilder
  }

  Widget _buildDesktopHeader(BuildContext context, bool canEdit, [Commande? liveCmd]) {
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
              'Détail commande',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
            ),
          ),
          if (canEdit)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Modifier',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => EditCommandeScreen(commande: liveCmd ?? commande),
                ),
              ),
            ),
        ],
      ),
    );
  }

  bool _canLivreurAct(Commande currentCommande) {
    return currentCommande.status == CommandeStatus.priseEnCharge ||
        currentCommande.status == CommandeStatus.enCours ||
        currentCommande.status == CommandeStatus.enAttentePaiement;
  }

  bool _canLivreurRemitFunds(Commande currentCommande) {
    final paid = _isClientPaymentCaptured(currentCommande);
    return currentCommande.status == CommandeStatus.livree &&
        paid &&
        currentCommande.fundsRemittedToPlatformAt == null;
  }

  bool _shouldShowPlatformRemittanceSection(Commande currentCommande) {
    final paid = _isClientPaymentCaptured(currentCommande);
    return currentCommande.status == CommandeStatus.livree &&
        (paid || currentCommande.fundsRemittedToPlatformAt != null);
  }

  bool _shouldShowPartnerSettlementSection(Commande currentCommande) {
    final paid = _isClientPaymentCaptured(currentCommande);
    return currentCommande.status == CommandeStatus.livree &&
        (paid || _isPartnerSettlementDone(currentCommande));
  }

  bool _canAdminConfirmPlatformFunds(Commande currentCommande) {
    return currentCommande.status == CommandeStatus.livree &&
        currentCommande.fundsRemittedToPlatformAt != null &&
        currentCommande.platformFundsConfirmedAt == null;
  }

  bool _shouldShowWarehouseReturnReceiptSection(Commande currentCommande) {
    return currentCommande.status == CommandeStatus.retournee ||
        currentCommande.warehouseReturnReceivedAt != null;
  }

  bool _canConfirmWarehouseReturnReceipt(Commande currentCommande) {
    return currentCommande.status == CommandeStatus.retournee &&
        currentCommande.warehouseReturnReceivedAt == null;
  }

  bool _isClientPaymentCaptured(Commande currentCommande) {
    return currentCommande.paymentStatus == PaymentStatus.payeEspeces ||
        currentCommande.paymentStatus == PaymentStatus.payeWave ||
        currentCommande.paymentStatus == PaymentStatus.remis;
  }

  bool _isPartnerSettlementDone(Commande currentCommande) {
    return currentCommande.partnerSettlementAt != null ||
        currentCommande.paymentStatus == PaymentStatus.remis;
  }

  Widget _buildWarehouseReturnReceiptSection(
    BuildContext context,
    Commande currentCommande, {
    required bool canConfirm,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('Réception du retour'),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StreamBuilder<AppUser?>(
                  stream: currentCommande.livreurId == null
                      ? Stream.value(null)
                      : UserService().streamUserByRole(
                          currentCommande.livreurId!,
                          UserRole.livreur,
                        ),
                  builder: (context, snap) {
                    final livreur = snap.data;
                    return _DetailRow(
                      'Livreur concerné',
                      livreur?.displayName ?? 'Livreur assigné',
                    );
                  },
                ),
                _DetailRow('Quantité retournée', '${currentCommande.quantity}'),
                if (currentCommande.failureReason != null)
                  _DetailRow(
                    'Motif du retour',
                    currentCommande.failureReason!.label,
                  ),
                if (currentCommande.failureComment?.isNotEmpty ?? false)
                  _DetailRow('Commentaire', currentCommande.failureComment!),
                _DetailRow(
                  'Statut',
                  currentCommande.warehouseReturnReceivedAt != null
                      ? 'Retour physiquement reçu à l\'entrepôt'
                      : 'Retour signalé, réception à confirmer',
                ),
                if (currentCommande.warehouseReturnReceivedAt != null)
                  _DetailRow(
                    'Date de réception',
                    formatDate(currentCommande.warehouseReturnReceivedAt!),
                  ),
                if (canConfirm &&
                    _canConfirmWarehouseReturnReceipt(currentCommande)) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _confirmWarehouseReturnReceipt(context),
                      icon: const Icon(Icons.assignment_turned_in_outlined),
                      label: const Text('Confirmer la réception du retour'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepOrange,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildPartnerSettlementSection(
    BuildContext context,
    Commande currentCommande, {
    required bool isAdmin,
    required bool isPartenaire,
  }) {
    final settlementId = currentCommande.partnerSettlementId;
    if (settlementId != null && settlementId.isNotEmpty) {
      return StreamBuilder<PartnerSettlement?>(
        stream: _partnerSettlementService.streamSettlementById(settlementId),
        builder: (context, settlementSnap) {
          final settlement = settlementSnap.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionTitle('Versement partenaire'),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _DetailRow(
                        'Statut',
                        'Commande incluse dans un versement groupé',
                      ),
                      if (currentCommande.partnerSettlementAt != null)
                        _DetailRow(
                          'Date de versement',
                          formatDate(currentCommande.partnerSettlementAt!),
                        )
                      else if (settlement != null)
                        _DetailRow(
                          'Date de versement',
                          formatDate(settlement.createdAt),
                        ),
                      if (settlement != null) ...[
                        _DetailRow(
                          'Période',
                          _formatSettlementPeriod(settlement),
                        ),
                        _DetailRow(
                          'Lot de versement',
                          '${settlement.deliveredCount} commande(s)',
                        ),
                        _DetailRow(
                          'Montant du lot',
                          formatCurrency(settlement.netAmount),
                        ),
                      ],
                      if (isAdmin) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Le détail interne et la preuve complète restent visibles dans Finances.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (settlement != null)
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PartnerSettlementDetailScreen(
                                  settlementId: settlementId,
                                  preloadedSettlement: settlement,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.receipt_long_outlined),
                            label: const Text('Voir le lot de versement'),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (settlement?.proofPhotoUrl.isNotEmpty == true) ...[
                const SizedBox(height: 8),
                _SectionTitle('Preuve de versement partenaire'),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CachedNetworkImage(
                        imageUrl: settlement!.proofPhotoUrl,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        placeholder: (_, _) => const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        errorWidget: (_, _, _) => const Padding(
                          padding: EdgeInsets.all(24),
                          child: Icon(Icons.broken_image, size: 48),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
            ],
          );
        },
      );
    }

    final settled = _isPartnerSettlementDone(currentCommande);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle('Versement partenaire'),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailRow(
                  'Statut',
                  settled
                      ? 'Versement enregistré'
                      : 'En attente du prochain versement groupé',
                ),
                if (currentCommande.partnerSettlementAt != null)
                  _DetailRow(
                    'Date de versement',
                    formatDate(currentCommande.partnerSettlementAt!),
                  ),
                _DetailRow(
                  'Workflow',
                  currentCommande.platformFundsConfirmedAt != null
                      ? 'Le versement se fait désormais depuis Finances, par partenaire et par période.'
                      : 'Le versement sera possible après confirmation des fonds par la plateforme.',
                ),
                if (isAdmin) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Utilisez l’écran Finances pour joindre la preuve et valider le lot.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ] else if (isPartenaire) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Vous verrez ici la preuve une fois le versement groupé effectué.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  String _formatSettlementPeriod(PartnerSettlement settlement) {
    final sameDay =
        settlement.periodStartAt.year == settlement.periodEndAt.year &&
        settlement.periodStartAt.month == settlement.periodEndAt.month &&
        settlement.periodStartAt.day == settlement.periodEndAt.day;
    if (sameDay) {
      return formatDate(settlement.periodStartAt);
    }
    return '${formatDate(settlement.periodStartAt)} au ${formatDate(settlement.periodEndAt)}';
  }

  double _platformRemittanceAmount(Commande currentCommande) {
    final livreurShare = _livreurNetDeliveryFee(currentCommande.deliveryFee);
    final amount = currentCommande.totalAmount - livreurShare;
    return amount < 0 ? 0 : amount;
  }

  double _livreurNetDeliveryFee(double deliveryFee) =>
      deliveryFee * (1 - CommandeDetailScreen._livreurCommissionRate);

  Widget _buildLivreurActions(BuildContext context, Commande currentCommande) {
    final commandeService = CommandeService();
    final userId = context.read<AppState>().userId;

    // Si un problème est signalé et non résolu, bloquer toutes les actions
    // livreur (sauf l'info d'attente) jusqu'à correction par closeuse/admin.
    if (currentCommande.hasIssue) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.hourglass_top_rounded, size: 20, color: AppColors.warning),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  currentCommande.issueEscalatedToAdmin
                      ? 'Problème signalé. En attente de correction par l\'admin...'
                      : 'Problème signalé. En attente de correction par la closeuse...',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.warning,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: () => _showReportIssueDialog(context),
            icon: const Icon(Icons.report_problem_outlined, color: AppColors.warning),
            label: const Text('Signaler un problème'),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: AppColors.warning),
            ),
          ),
        ),
        // ── Prise en charge: Contacter le client ──
        if (currentCommande.status == CommandeStatus.priseEnCharge) ...[
          // Boutons appeler
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () => launchUrl(Uri.parse('tel:${currentCommande.client.phone}')),
              icon: const Icon(Icons.phone),
              label: Text('Appeler le client'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
              ),
            ),
          ),
          if (currentCommande.client.phoneSecondary != null &&
              currentCommande.client.phoneSecondary!.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('tel:${currentCommande.client.phoneSecondary}')),
                icon: const Icon(Icons.phone),
                label: Text('Tel. secondaire'),
              ),
            ),
          ],
          const SizedBox(height: 12),
          // Disponible / Indisponible
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () => _showIndisponibleDialog(context),
                    icon: Icon(Icons.close, color: AppColors.error),
                    label: Text('Indisponible', style: TextStyle(color: AppColors.error)),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: AppColors.error),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      try {
                        await commandeService.updateStatus(
                          commandeId: commande.id,
                          newStatus: CommandeStatus.enCours,
                          userId: userId,
                        );
                        if (context.mounted) showSnackBar(context, 'Commande en route');
                      } catch (e) {
                        if (context.mounted) showSnackBar(context, '$e', isError: true);
                      }
                    },
                    icon: const Icon(Icons.people),
                    label: const Text('Disponible'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
        // ── En cours: Arrive chez le client ──
        if (currentCommande.status == CommandeStatus.enCours) ...[
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: () => _markAwaitingPayment(context),
              icon: const Icon(Icons.place),
              label: const Text('Arrive chez le client'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.enAttentePaiementStatus,
              ),
            ),
          ),
        ],
        // ── En attente de paiement: Paiement recu + Echouee ──
        if (currentCommande.status == CommandeStatus.enAttentePaiement) ...[
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: () => _markDelivered(context),
              icon: const Icon(Icons.payments),
              label: const Text('Paiement recu'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.livree,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: OutlinedButton.icon(
              onPressed: () => _showFailureDialog(context),
              icon: Icon(Icons.error_outline, color: AppColors.error),
              label: Text(
                'Tentative echouee',
                style: TextStyle(color: AppColors.error),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: AppColors.error),
              ),
            ),
          ),
        ],
      ],
    );
  }

  void _showReportIssueDialog(BuildContext context) {
    final commentCtrl = TextEditingController();
    final commandeService = CommandeService();
    final userId = context.read<AppState>().userId;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Signaler un problème'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Décrivez le problème que vous rencontrez avec les informations de la commande.',
                style: TextStyle(fontSize: 13, color: AppColors.secondaryLabel),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: commentCtrl,
                maxLines: 4,
                maxLength: 1000,
                decoration: const InputDecoration(
                  hintText: 'Décrivez le problème...',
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
            onPressed: commentCtrl.text.trim().isEmpty
                ? null
                : () async {
                    try {
                      await commandeService.reportIssue(
                        commandeId: commande.id,
                        userId: userId,
                        issueReport: commentCtrl.text.trim(),
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        showSnackBar(context, 'Problème signalé avec succès');
                      }
                    } catch (e) {
                      if (context.mounted) showSnackBar(context, '$e', isError: true);
                    }
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warning,
              foregroundColor: Colors.white,
            ),
            child: const Text('Signaler'),
          ),
        ],
      ),
    );
  }

  void _showIndisponibleDialog(BuildContext context) {
    FailureReason? selectedReason;
    final commentCtrl = TextEditingController();
    final commandeService = CommandeService();
    final userId = context.read<AppState>().userId;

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
                        try {
                          if (isRelance) {
                            await commandeService.markTentativeEchouee(
                              commandeId: commande.id,
                              userId: userId,
                              failureReason: selectedReason!,
                              commande: commande,
                              failureComment: commentCtrl.text.trim().isNotEmpty
                                  ? commentCtrl.text.trim()
                                  : null,
                            );
                          } else {
                            await commandeService.updateStatus(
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
                          if (context.mounted) {
                            showSnackBar(
                              context,
                              isRelance
                                  ? 'Commande en échec — relancez-la depuis le tableau de bord'
                                  : 'Commande libérée',
                            );
                            Navigator.pop(context);
                          }
                        } catch (e) {
                          if (context.mounted) showSnackBar(context, '$e', isError: true);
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

  Future<void> _markAwaitingPayment(BuildContext context) async {
    final userId = context.read<AppState>().userId;
    try {
      await CommandeService().markAsAwaitingPayment(
        commandeId: commande.id,
        userId: userId,
      );
      if (context.mounted) showSnackBar(context, 'En attente de paiement');
    } catch (e) {
      if (context.mounted) showSnackBar(context, '$e', isError: true);
    }
  }

  Future<void> _markDelivered(BuildContext context) async {
    // 1. Sélection du mode de paiement
    final paymentStatus = await _showDeliveryPaymentDialog(context);
    if (paymentStatus == null) return;
    if (!context.mounted) return;

    // 2. Enregistrer le statut livrée
    final userId = context.read<AppState>().userId;
    final commandeService = CommandeService();
    await commandeService.markAsDelivered(
      commandeId: commande.id,
      userId: userId,
      paymentStatus: paymentStatus,
      commande: commande,
    );

    if (context.mounted) Navigator.pop(context);
  }

  Future<void> _markFundsRemittedToPlatform(BuildContext context) async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(
      source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (photo == null) return;
    if (!context.mounted) return;

    final bytes = await photo.readAsBytes();
    if (!context.mounted) return;

    final confirmed = await _showProofPreviewDialog(
      context,
      bytes,
      title: 'Confirmer la preuve de remise',
      message:
          'Cette photo sera enregistrée comme preuve de remise des fonds a la plateforme.',
    );
    if (confirmed != true) return;
    if (!context.mounted) return;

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
      if (context.mounted) Navigator.pop(context);
      if (context.mounted) {
        showSnackBar(context, 'Erreur upload photo: $e', isError: true);
      }
      return;
    }

    if (!context.mounted) return;
    Navigator.pop(context);

    if (proofPhotoUrl == null) {
      showSnackBar(context, 'Echec de l\'upload. Reessayez.', isError: true);
      return;
    }

    final userId = context.read<AppState>().userId;
    final commandeService = CommandeService();
    await commandeService.markFundsRemittedToPlatform(
      commandeId: commande.id,
      userId: userId,
      proofPhotoUrl: proofPhotoUrl,
    );

    if (context.mounted) {
      showSnackBar(context, 'Remise enregistree avec succes');
      Navigator.pop(context);
    }
  }

  Future<void> _confirmFundsReceivedByPlatform(BuildContext context) async {
    final confirm = await showConfirmDialog(
      context,
      title: 'Confirmer la reception',
      message:
          'Confirmer que la plateforme a bien recu les fonds de cette commande ?',
      confirmText: 'Confirmer',
    );
    if (confirm != true) return;
    if (!context.mounted) return;

    final userId = context.read<AppState>().userId;
    final commandeService = CommandeService();
    await commandeService.confirmFundsReceivedByPlatform(
      commandeId: commande.id,
      userId: userId,
    );

    if (!context.mounted) return;
    showSnackBar(context, 'Reception des fonds confirmee');
  }

  Widget _buildProofPhotoCard(String imageUrl) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: CachedNetworkImage(
            imageUrl: imageUrl,
            width: double.infinity,
            fit: BoxFit.cover,
            placeholder: (context, url) => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            errorWidget: (context, url, error) => const Padding(
              padding: EdgeInsets.all(24),
              child: Icon(Icons.broken_image, size: 48),
            ),
          ),
        ),
      ),
    );
  }

  Future<WarehouseReturnDisposition?> _showDispositionDialog(BuildContext context) {
    return showDialog<WarehouseReturnDisposition?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Disposition du retour'),
        content: const Text('Quel est l\'état du produit retourné ?'),
        actions: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, WarehouseReturnDisposition.restockVendable),
                child: const Text('Bon état (réintégrer au stock)'),
              ),
              const SizedBox(height: 6),
              OutlinedButton(
                onPressed: () => Navigator.pop(ctx, WarehouseReturnDisposition.stockEndommage),
                child: const Text('Endommagé (stock endommagé)'),
              ),
              const SizedBox(height: 6),
              OutlinedButton(
                onPressed: () => Navigator.pop(ctx, WarehouseReturnDisposition.stockQuarantaine),
                child: const Text('À contrôler (quarantaine)'),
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

  Future<void> _confirmWarehouseReturnReceipt(BuildContext context) async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(
      source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (photo == null) return;
    if (!context.mounted) return;

    final bytes = await photo.readAsBytes();
    if (!context.mounted) return;

    final confirmed = await _showProofPreviewDialog(
      context,
      bytes,
      title: 'Confirmer la réception du retour',
      message:
          'Cette photo sera enregistrée comme preuve de réception du produit retourné à l\'entrepôt.',
    );
    if (confirmed != true) return;
    if (!context.mounted) return;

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
              Text('Upload de la preuve de réception...'),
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
            'warehouse_return_${commande.id}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
    } catch (e) {
      if (context.mounted) Navigator.pop(context);
      if (context.mounted) {
        showSnackBar(context, 'Erreur upload photo: $e', isError: true);
      }
      return;
    }

    if (!context.mounted) return;
    Navigator.pop(context);

    if (proofPhotoUrl == null) {
      showSnackBar(context, 'Échec de l\'upload. Réessayez.', isError: true);
      return;
    }

    final disposition = await _showDispositionDialog(context);
    if (disposition == null) return;
    if (!context.mounted) return;

    await CommandeService().confirmWarehouseReturnReceipt(
      commandeId: commande.id,
      stockManagerId: context.read<AppState>().userId,
      proofPhotoUrl: proofPhotoUrl,
      disposition: disposition,
    );

    if (!context.mounted) return;
    showSnackBar(context, 'Réception du retour confirmée');
  }

  Future<bool?> _showProofPreviewDialog(
    BuildContext context,
    Uint8List bytes, {
    String title = 'Confirmer la photo',
    String message = 'Cette photo sera enregistrée comme preuve de livraison.',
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
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                ),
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

  Future<PaymentStatus?> _showDeliveryPaymentDialog(BuildContext context) {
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

  bool _isDamageFailureReason(FailureReason reason) {
    return reason == FailureReason.produitCasse ||
        reason == FailureReason.produitEndommage;
  }

  bool _supportsRescheduleDate(FailureReason reason) {
    return reason == FailureReason.clientIndisponible ||
        reason == FailureReason.reporte;
  }

  String _proofSectionTitle(Commande currentCommande) {
    final reason = currentCommande.failureReason;
    if (currentCommande.status == CommandeStatus.retournee &&
        reason != null &&
        _isDamageFailureReason(reason)) {
      return 'Preuve du problème colis';
    }
    return 'Preuve de livraison';
  }

  void _showFailureDialog(BuildContext context) {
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
                      .where((reason) => !_isDamageFailureReason(reason))
                      .map(
                        (reason) => DropdownMenuItem(
                          value: reason,
                          child: Text(reason.label),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    setDialogState(() {
                      selectedReason = value;
                      if (value == null || !_supportsRescheduleDate(value)) {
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
                    _supportsRescheduleDate(selectedReason!)) ...[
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
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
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

                final commandeService = CommandeService();
                final userId = context.read<AppState>().userId;

                await commandeService.markTentativeEchouee(
                  commandeId: commande.id,
                  userId: userId,
                  failureReason: selectedReason!,
                  commande: commande,
                  failureComment: commentCtrl.text.trim(),
                  scheduledRetryDate: scheduledRetryDate,
                );

                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Confirmer'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showReturnIssueDialog(BuildContext context) async {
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
                    .where((reason) => _isDamageFailureReason(reason))
                    .map(
                      (reason) => DropdownMenuItem(
                        value: reason,
                        child: Text(reason.label),
                      ),
                    )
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
                context,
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
    BuildContext context, {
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
    if (!context.mounted) return;

    final bytes = await photo.readAsBytes();
    if (!context.mounted) return;

    final confirmed = await _showProofPreviewDialog(
      context,
      bytes,
      title: 'Confirmer la preuve du problème colis',
      message:
          'Cette photo sera enregistrée comme preuve de l\'état actuel du produit retourné.',
    );
    if (confirmed != true) return;
    if (!context.mounted) return;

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
      if (context.mounted) Navigator.pop(context);
      if (context.mounted) {
        showSnackBar(context, 'Erreur upload photo: $e', isError: true);
      }
      return;
    }

    if (!context.mounted) return;
    Navigator.pop(context);

    if (proofPhotoUrl == null) {
      showSnackBar(context, 'Échec de l\'upload. Réessayez.', isError: true);
      return;
    }

    final commandeService = CommandeService();
    final userId = context.read<AppState>().userId;

    await commandeService.updateStatus(
      commandeId: commande.id,
      newStatus: CommandeStatus.retournee,
      userId: userId,
      failureReason: reason,
      failureComment: comment,
      proofPhotoUrl: proofPhotoUrl,
    );

    if (!context.mounted) return;
    Navigator.pop(context);
  }

  Future<void> _cancelCommande(BuildContext context) async {
    final confirm = await showConfirmDialog(
      context,
      title: 'Annuler la commande',
      message: 'Cette action est irréversible. Confirmer ?',
      confirmText: 'Annuler la commande',
    );
    if (confirm != true) return;
    if (!context.mounted) return;

    final commandeService = CommandeService();
    final userId = context.read<AppState>().userId;

    await commandeService.cancelCommande(commande.id, userId);
    if (!context.mounted) return;
    Navigator.pop(context);
  }

  Future<void> _deleteCommandePermanently(
    BuildContext context,
    Commande liveCommande,
  ) async {
    final inSettlement = (liveCommande.partnerSettlementId ?? '').isNotEmpty;

    final messages = <String>[
      'Cette commande sera SUPPRIMÉE définitivement et disparaîtra des tableaux de bord. Action irréversible.',
      'Aucun stock ne sera modifié.',
      if (inSettlement)
        '⚠️ Cette commande appartient à un règlement partenaire — la suppression sera refusée tant qu\'elle n\'est pas détachée du règlement.',
    ];

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer définitivement ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final m in messages) ...[
              Text(m, style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 8),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    if (!context.mounted) return;

    final commandeService = CommandeService();
    final adminId = context.read<AppState>().userId;
    try {
      await commandeService.deleteCommandePermanently(
        commandeId: liveCommande.id,
        adminId: adminId,
      );
      if (!context.mounted) return;
      showSnackBar(context, 'Commande supprimée définitivement');
      Navigator.pop(context);
    } catch (e) {
      if (!context.mounted) return;
      showSnackBar(context, '$e', isError: true);
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title.toUpperCase(),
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

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;
  const _DetailRow(this.label, this.value, {this.isBold = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.tertiaryLabel,
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: isBold ? FontWeight.w600 : FontWeight.w400,
                color: isBold ? AppColors.label : AppColors.label,
                letterSpacing: -0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModificationHistorySection extends StatelessWidget {
  final String commandeId;
  const _ModificationHistorySection({required this.commandeId});

  static const _fieldLabels = {
    'client.name': 'Nom client',
    'client.phone': 'Téléphone',
    'client.phoneSecondary': 'Tél. secondaire',
    'client.address': 'Adresse',
    'client.landmark': 'Point de repère',
    'note': 'Note',
    'zoneId': 'Zone',
    'produitId': 'Produit (ID)',
    'produitNom': 'Produit',
    'produitPhotoUrl': 'Photo produit',
    'quantity': 'Quantité',
    'price': 'Prix',
    'deliveryFee': 'Frais livraison',
    'deliveryFeeChargedTo': 'Livraison facturée à',
    'shippingFee': "Frais d'expédition",
    'shippingFeeChargedTo': 'Expédition facturée à',
    'totalAmount': 'Montant total',
  };

  static const _roleLabels = {
    'admin': 'Admin',
    'closeuse': 'Closeuse',
  };

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: CommandeService().getModificationHistory(commandeId),
      builder: (context, snapshot) {
        final mods = snapshot.data ?? [];
        if (mods.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionTitle('Modifications (${mods.length})'),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                children: mods.map((mod) {
                  final ts = (mod['timestamp'] as Timestamp?)?.toDate();
                  final role = _roleLabels[mod['userRole']] ?? mod['userRole'] ?? '?';
                  final changes = (mod['changes'] as Map<String, dynamic>?) ?? {};
                  final reason = mod['reason'] as String?;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.edit_note, size: 16, color: AppColors.primary),
                            const SizedBox(width: 6),
                            Text(
                              role,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                            const Spacer(),
                            if (ts != null)
                              Text(
                                _formatDate(ts),
                                style: const TextStyle(fontSize: 11, color: AppColors.tertiaryLabel),
                              ),
                          ],
                        ),
                        if (reason != null && reason.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Suite au signalement: $reason',
                            style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: AppColors.warning),
                          ),
                        ],
                        const SizedBox(height: 6),
                        ...changes.entries.map((entry) {
                          final fieldLabel = _fieldLabels[entry.key] ?? entry.key;
                          final avant = entry.value['avant']?.toString() ?? '—';
                          final apres = entry.value['apres']?.toString() ?? '—';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 100,
                                  child: Text(
                                    fieldLabel,
                                    style: const TextStyle(fontSize: 12, color: AppColors.secondaryLabel),
                                  ),
                                ),
                                Expanded(
                                  child: RichText(
                                    text: TextSpan(
                                      style: const TextStyle(fontSize: 12, color: AppColors.label),
                                      children: [
                                        TextSpan(
                                          text: avant,
                                          style: const TextStyle(
                                            decoration: TextDecoration.lineThrough,
                                            color: AppColors.error,
                                          ),
                                        ),
                                        const TextSpan(text: ' → '),
                                        TextSpan(
                                          text: apres,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.success,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                        const Divider(height: 16),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 20),
          ],
        );
      },
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}

class _TimelineItem extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  const _TimelineItem(this.title, this.subtitle, this.icon, this.color);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, color: color, size: 15),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                    letterSpacing: -0.2,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.tertiaryLabel,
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
