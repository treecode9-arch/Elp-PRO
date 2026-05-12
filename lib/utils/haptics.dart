import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// Lightweight haptic feedback helpers.
/// No-ops on web; maps to iOS/Android system haptics on mobile.
class Haptics {
  Haptics._();

  /// Light tap — tab switch, toggle
  static void light() {
    if (kIsWeb) return;
    HapticFeedback.lightImpact();
  }

  /// Medium tap — selection confirm, button press
  static void medium() {
    if (kIsWeb) return;
    HapticFeedback.mediumImpact();
  }

  /// Heavy tap — important action (livraison confirmée, commande créée)
  static void heavy() {
    if (kIsWeb) return;
    HapticFeedback.heavyImpact();
  }

  /// Success — positive outcome
  static void success() {
    if (kIsWeb) return;
    HapticFeedback.mediumImpact();
  }

  /// Warning — destructive or attention-needed action
  static void warning() {
    if (kIsWeb) return;
    HapticFeedback.heavyImpact();
  }

  /// Selection tick — list item selection, swipe threshold
  static void selection() {
    if (kIsWeb) return;
    HapticFeedback.selectionClick();
  }
}
