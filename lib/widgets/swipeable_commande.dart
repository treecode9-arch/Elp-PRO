import 'package:flutter/material.dart';
import '../config/app_constants.dart';
import '../utils/haptics.dart';

/// A swipeable wrapper for commande cards.
/// Swipe right → primary action (e.g. confirm, deliver)
/// Swipe left  → secondary action (e.g. details, return)
///
/// Pass null to [onSwipeRight] or [onSwipeLeft] to disable that direction.
class SwipeableCommande extends StatelessWidget {
  final Widget child;
  final VoidCallback? onSwipeRight;
  final VoidCallback? onSwipeLeft;
  final String? rightLabel;
  final String? leftLabel;
  final IconData rightIcon;
  final IconData leftIcon;
  final Color rightColor;
  final Color leftColor;
  final Key dismissKey;

  const SwipeableCommande({
    super.key,
    required this.child,
    required this.dismissKey,
    this.onSwipeRight,
    this.onSwipeLeft,
    this.rightLabel,
    this.leftLabel,
    this.rightIcon = Icons.check_circle_outline,
    this.leftIcon = Icons.info_outline,
    this.rightColor = AppColors.success,
    this.leftColor = AppColors.primary,
  });

  @override
  Widget build(BuildContext context) {
    if (onSwipeRight == null && onSwipeLeft == null) return child;

    return Dismissible(
      key: dismissKey,
      confirmDismiss: (direction) async {
        Haptics.medium();
        if (direction == DismissDirection.startToEnd && onSwipeRight != null) {
          onSwipeRight!();
        } else if (direction == DismissDirection.endToStart && onSwipeLeft != null) {
          onSwipeLeft!();
        }
        return false; // never actually dismiss — just trigger action
      },
      direction: _direction,
      background: onSwipeRight != null
          ? _SwipeBackground(
              alignment: Alignment.centerLeft,
              color: rightColor,
              icon: rightIcon,
              label: rightLabel ?? 'Confirmer',
            )
          : const SizedBox.shrink(),
      secondaryBackground: onSwipeLeft != null
          ? _SwipeBackground(
              alignment: Alignment.centerRight,
              color: leftColor,
              icon: leftIcon,
              label: leftLabel ?? 'Détails',
            )
          : const SizedBox.shrink(),
      child: child,
    );
  }

  DismissDirection get _direction {
    if (onSwipeRight != null && onSwipeLeft != null) {
      return DismissDirection.horizontal;
    }
    if (onSwipeRight != null) return DismissDirection.startToEnd;
    if (onSwipeLeft != null) return DismissDirection.endToStart;
    return DismissDirection.none;
  }
}

class _SwipeBackground extends StatelessWidget {
  final AlignmentGeometry alignment;
  final Color color;
  final IconData icon;
  final String label;

  const _SwipeBackground({
    required this.alignment,
    required this.color,
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final isLeft = alignment == Alignment.centerLeft;
    return Container(
      alignment: alignment,
      padding: EdgeInsets.only(left: isLeft ? 24 : 0, right: isLeft ? 0 : 24),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isLeft) ...[
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(width: 8),
          ],
          Icon(icon, color: color, size: 28),
          if (isLeft) ...[
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}
