import 'package:flutter/material.dart';
import '../config/app_constants.dart';
import '../models/enums.dart';
import '../models/produit_catalogue.dart';
import '../services/catalogue_service.dart';
import '../utils/haptics.dart';
import '../utils/helpers.dart';
import 'product_image.dart';

class StatusBadge extends StatelessWidget {
  final CommandeStatus status;

  const StatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = getStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
      ),
    );
  }
}

class PaymentBadge extends StatelessWidget {
  final PaymentStatus status;

  const PaymentBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = getPaymentStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.1,
        ),
      ),
    );
  }
}

class ProductThumbnail extends StatefulWidget {
  final String? productId;
  final String? photoUrl;
  final double size;
  final BorderRadius borderRadius;

  const ProductThumbnail({
    super.key,
    this.productId,
    this.photoUrl,
    this.size = 56,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
  });

  @override
  State<ProductThumbnail> createState() => _ProductThumbnailState();
}

class _ProductThumbnailState extends State<ProductThumbnail> {
  final CatalogueService _catalogueService = CatalogueService();

  @override
  Widget build(BuildContext context) {
    final directPhotoUrl = widget.photoUrl;
    if (directPhotoUrl != null && directPhotoUrl.isNotEmpty) {
      return ProductImage(
        imageUrl: directPhotoUrl,
        width: widget.size,
        height: widget.size,
        borderRadius: widget.borderRadius,
      );
    }

    final productId = widget.productId;
    if (productId == null || productId.isEmpty) {
      return ProductImage(
        imageUrl: null,
        width: widget.size,
        height: widget.size,
        borderRadius: widget.borderRadius,
      );
    }

    return StreamBuilder<ProduitCatalogue?>(
      stream: _catalogueService.watchProduitById(productId),
      builder: (context, snapshot) {
        return ProductImage(
          imageUrl: snapshot.data?.photoUrl,
          width: widget.size,
          height: widget.size,
          borderRadius: widget.borderRadius,
        );
      },
    );
  }
}

class CommandeCard extends StatelessWidget {
  final String clientName;
  final String clientPhone;
  final String product;
  final String? productId;
  final String? productPhotoUrl;
  final String address;
  final CommandeStatus status;
  final PaymentStatus paymentStatus;
  final double totalAmount;
  final DateTime createdAt;
  final String? closeuseNom;
  final VoidCallback? onTap;
  final List<Widget>? actions;
  final bool hasIssue;

  const CommandeCard({
    super.key,
    required this.clientName,
    required this.clientPhone,
    required this.product,
    this.productId,
    this.productPhotoUrl,
    required this.address,
    required this.status,
    required this.paymentStatus,
    required this.totalAmount,
    required this.createdAt,
    this.closeuseNom,
    this.onTap,
    this.actions,
    this.hasIssue = false,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = getStatusColor(status);
    final isWide = MediaQuery.of(context).size.width >= 900;

    if (isWide) {
      return _buildDesktopCard(statusColor);
    }
    return _buildMobileCard(statusColor);
  }

  Widget _buildDesktopCard(Color statusColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        elevation: 0,
        shadowColor: Colors.black.withValues(alpha: 0.03),
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: hasIssue
                  ? AppColors.warning.withValues(alpha: 0.5)
                  : const Color(0xFFD2D2D7).withValues(alpha: 0.3),
              width: hasIssue ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              InkWell(
                onTap: onTap != null ? () { Haptics.selection(); onTap!(); } : null,
                borderRadius: BorderRadius.circular(16),
                hoverColor: const Color(0xFFF5F5F7),
                splashColor: const Color(0xFF0071E3).withValues(alpha: 0.05),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    children: [
                      // Product photo
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFD2D2D7).withValues(alpha: 0.2),
                            width: 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ProductPhoto(productId: productId, photoUrl: productPhotoUrl),
                      ),
                      const SizedBox(width: 16),
                      
                      // Client + product info
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    clientName,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: -0.3,
                                      color: Color(0xFF1D1D1F),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (hasIssue) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.warning.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.report_problem_outlined,
                                          size: 12,
                                          color: AppColors.warning,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Problème',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.warning,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  Icons.phone_outlined,
                                  size: 14,
                                  color: const Color(0xFF86868B),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  clientPhone,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    color: Color(0xFF86868B),
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5F5F7),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                product,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF1D1D1F),
                                  letterSpacing: -0.2,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            ),
                            if (closeuseNom != null && closeuseNom!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              if (closeuseNom == 'Admin')
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFAF52DE).withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'Admin',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFAF52DE),
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                )
                              else
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.person_outline,
                                      size: 14,
                                      color: Color(0xFF86868B),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      closeuseNom!,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: Color(0xFF86868B),
                                        letterSpacing: -0.2,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      
                      // Address
                      Expanded(
                        flex: 2,
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5F5F7),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.location_on_outlined,
                                size: 16,
                                color: Color(0xFF86868B),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                address,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF86868B),
                                  height: 1.4,
                                  letterSpacing: -0.2,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 20),
                      
                      // Amount + Payment
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatCurrency(totalAmount),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1D1D1F),
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          PaymentBadge(status: paymentStatus),
                        ],
                      ),
                      const SizedBox(width: 20),
                      
                      // Status + Date
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: statusColor.withValues(alpha: 0.2),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _statusIcon(status),
                                  size: 14,
                                  color: statusColor,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  status.label,
                                  style: TextStyle(
                                    color: statusColor,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _timeAgo(createdAt),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF86868B),
                              letterSpacing: -0.1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: const Color(0xFFD2D2D7),
                      ),
                    ],
                  ),
                ),
              ),
              if (actions != null && actions!.isNotEmpty)
                Container(
                  height: 1,
                  color: const Color(0xFFD2D2D7).withValues(alpha: 0.2),
                ),
              if (actions != null && actions!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: _buildActionButtons(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildActionButtons() {
    if (actions == null || actions!.isEmpty) return [];
    final widgets = <Widget>[];
    for (int i = 0; i < actions!.length; i++) {
      widgets.add(actions![i]);
      if (i < actions!.length - 1) {
        widgets.add(const SizedBox(width: 8));
      }
    }
    return widgets;
  }

  String _timeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes}m';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours}h';
    if (diff.inDays < 7) return 'Il y a ${diff.inDays}j';
    return formatDate(date);
  }

  Widget _buildMobileCard(Color statusColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: hasIssue
              ? Border.all(color: AppColors.warning.withValues(alpha: 0.5), width: 2)
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            InkWell(
              onTap: onTap != null ? () { Haptics.selection(); onTap!(); } : null,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Large product photo on the left
                    SizedBox(
                      width: 110,
                      child: ProductPhoto(
                        productId: productId,
                        photoUrl: productPhotoUrl,
                      ),
                    ),

                    // Info on the right
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Client + status badge
                            Row(
                              children: [
                                if (hasIssue) ...[
                                  Icon(
                                    Icons.report_problem_outlined,
                                    size: 16,
                                    color: AppColors.warning,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Expanded(
                                  child: Text(
                                    clientName,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: -0.41,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                StatusBadge(status: status),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              clientPhone,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.tertiaryLabel,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),

                            // Product name
                            Text(
                              product,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AppColors.label,
                                letterSpacing: -0.2,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            if (closeuseNom != null && closeuseNom!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              if (closeuseNom == 'Admin')
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFAF52DE).withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: const Text(
                                    'Admin',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFAF52DE),
                                    ),
                                  ),
                                )
                              else
                                Row(
                                  children: [
                                    Icon(Icons.person_outline, size: 12, color: AppColors.quaternaryLabel),
                                    const SizedBox(width: 2),
                                    Expanded(
                                      child: Text(
                                        closeuseNom!,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.tertiaryLabel,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                            const SizedBox(height: 2),

                            // Address
                            Row(
                              children: [
                                Icon(Icons.location_on_outlined, size: 12, color: AppColors.quaternaryLabel),
                                const SizedBox(width: 2),
                                Expanded(
                                  child: Text(
                                    address,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.tertiaryLabel,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ),

                            const Spacer(),

                            // Footer: amount + payment + date
                            Row(
                              children: [
                                Flexible(
                                  fit: FlexFit.loose,
                                  child: Text(
                                    formatCurrency(totalAmount),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primary,
                                      letterSpacing: -0.3,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                PaymentBadge(status: paymentStatus),
                                const Spacer(),
                                Text(
                                  formatDate(createdAt),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AppColors.quaternaryLabel,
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
            if (actions != null && actions!.isNotEmpty)
              Container(
                height: 1,
                color: AppColors.separator.withValues(alpha: 0.3),
              ),
            if (actions != null && actions!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: _buildActionButtons(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  IconData _statusIcon(CommandeStatus s) {
    switch (s) {
      case CommandeStatus.enAttente:
        return Icons.schedule_outlined;
      case CommandeStatus.priseEnCharge:
        return Icons.pan_tool_outlined;
      case CommandeStatus.enCours:
        return Icons.delivery_dining_outlined;
      case CommandeStatus.enAttentePaiement:
        return Icons.payments_outlined;
      case CommandeStatus.livree:
        return Icons.check_circle_outline;
      case CommandeStatus.tentativeEchouee:
        return Icons.error_outline;
      case CommandeStatus.refusee:
        return Icons.block_outlined;
      case CommandeStatus.retournee:
        return Icons.undo_outlined;
      case CommandeStatus.annulee:
        return Icons.cancel_outlined;
    }
  }
}

class StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const StatCard({
    super.key,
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
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: TextStyle(fontSize: 11, color: Colors.grey[600]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class LoadingWidget extends StatelessWidget {
  final String? message;
  const LoadingWidget({super.key, this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (message != null) ...[
            const SizedBox(height: 16),
            Text(message!, style: const TextStyle(color: Colors.grey)),
          ],
        ],
      ),
    );
  }
}

class EmptyStateWidget extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  const EmptyStateWidget({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.secondaryFill,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, size: 30, color: AppColors.quaternaryLabel),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w500,
                color: AppColors.tertiaryLabel,
                letterSpacing: -0.41,
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.quaternaryLabel,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ProductPhoto extends StatelessWidget {
  final String? productId;
  final String? photoUrl;

  const ProductPhoto({super.key, this.productId, this.photoUrl});

  @override
  Widget build(BuildContext context) {
    if (photoUrl != null && photoUrl!.isNotEmpty) {
      return ProductImage(imageUrl: photoUrl);
    }
    if (productId != null && productId!.isNotEmpty) {
      return StreamBuilder<ProduitCatalogue?>(
        stream: CatalogueService().watchProduitById(productId!),
        builder: (context, snap) {
          return ProductImage(imageUrl: snap.data?.photoUrl);
        },
      );
    }
    return const ProductImage(imageUrl: null);
  }
}
