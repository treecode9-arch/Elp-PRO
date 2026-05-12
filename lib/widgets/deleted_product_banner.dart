import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_constants.dart';
import '../providers/app_state.dart' show AppState, DeletedProductAlert;

/// Shows a dismissible warning banner for each soft-deleted product
/// with a 30-second countdown before it disappears.
class DeletedProductBanner extends StatelessWidget {
  const DeletedProductBanner({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Consumer<AppState>(
      builder: (context, appState, _) {
        final alerts = appState.deletedProductAlerts;
        if (alerts.isEmpty) return child;

        return Column(
          children: [
            for (final entry in alerts.entries)
              _DeletedBannerItem(
                key: ValueKey(entry.key),
                alert: entry.value,
                onDismiss: () => appState.clearDeletedProductAlert(entry.key),
              ),
            Expanded(child: child),
          ],
        );
      },
    );
  }
}

class _DeletedBannerItem extends StatefulWidget {
  const _DeletedBannerItem({super.key, required this.alert, required this.onDismiss});

  final DeletedProductAlert alert;
  final VoidCallback onDismiss;

  @override
  State<_DeletedBannerItem> createState() => _DeletedBannerItemState();
}

class _DeletedBannerItemState extends State<_DeletedBannerItem> {
  Timer? _timer;
  late int _secondsRemaining;

  @override
  void initState() {
    super.initState();
    _secondsRemaining = widget.alert.secondsRemaining;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final remaining = widget.alert.secondsRemaining;
      if (remaining <= 0) {
        _timer?.cancel();
        widget.onDismiss();
        return;
      }
      if (mounted) {
        setState(() => _secondsRemaining = remaining);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.error.withValues(alpha: 0.95),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${widget.alert.produitNom} a été supprimé par l\'admin. Ce produit ne sera plus disponible dans $_secondsRemaining secondes.',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${_secondsRemaining}s',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 18),
                onPressed: widget.onDismiss,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
