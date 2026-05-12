import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/enums.dart';
import '../models/zone.dart';
import '../config/app_constants.dart';

Color getStatusColor(CommandeStatus status) {
  switch (status) {
    case CommandeStatus.enAttente:
      return AppColors.enAttente;
    case CommandeStatus.priseEnCharge:
      return AppColors.priseEnCharge;
    case CommandeStatus.enCours:
      return AppColors.enCours;
    case CommandeStatus.enAttentePaiement:
      return AppColors.enAttentePaiementStatus;
    case CommandeStatus.livree:
      return AppColors.livree;
    case CommandeStatus.tentativeEchouee:
      return AppColors.tentativeEchouee;
    case CommandeStatus.refusee:
      return AppColors.refusee;
    case CommandeStatus.retournee:
      return AppColors.retournee;
    case CommandeStatus.annulee:
      return AppColors.annulee;
  }
}

Color getPaymentStatusColor(PaymentStatus status) {
  switch (status) {
    case PaymentStatus.nonApplicable:
      return AppColors.nonApplicable;
    case PaymentStatus.enAttente:
      return AppColors.enAttentePaiement;
    case PaymentStatus.payeEspeces:
    case PaymentStatus.payeWave:
      return AppColors.paye;
    case PaymentStatus.remis:
      return AppColors.remis;
  }
}

String formatDate(DateTime date) {
  return DateFormat('dd/MM/yyyy HH:mm').format(date);
}

String formatDateShort(DateTime date) {
  return DateFormat('dd/MM/yyyy').format(date);
}

String formatCurrency(double amount) {
  return NumberFormat.currency(
    locale: 'fr_FR',
    symbol: 'FCFA',
    decimalDigits: 0,
  ).format(amount);
}

bool isValidEmail(String email) {
  return RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  ).hasMatch(email);
}

bool isValidPhone(String phone) {
  return RegExp(
    r'^\+?[0-9]{9,15}$',
  ).hasMatch(phone.replaceAll(RegExp(r'\s'), ''));
}

bool isValidPassword(String password) {
  if (password.length < AppConstants.minPasswordLength) return false;
  if (!RegExp(r'[A-Z]').hasMatch(password)) return false;
  if (!RegExp(r'[0-9]').hasMatch(password)) return false;
  return true;
}

void showSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: isError ? AppColors.error : AppColors.success,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
  );
}

Future<bool?> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = 'Confirmer',
  String cancelText = 'Annuler',
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelText),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmText),
        ),
      ],
    ),
  );
}

// ── Détection de zone depuis une adresse ──────────────────────────────────────

String normalizeForZoneSearch(String text) {
  return text
      .toLowerCase()
      .replaceAll(RegExp(r'[àâä]'), 'a')
      .replaceAll(RegExp(r'[éèêë]'), 'e')
      .replaceAll(RegExp(r'[îï]'), 'i')
      .replaceAll(RegExp(r'[ôö]'), 'o')
      .replaceAll(RegExp(r'[ùûü]'), 'u')
      .replaceAll(RegExp(r'[ç]'), 'c')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

List<String> _zoneSearchTerms(DeliveryZone zone) {
  final terms = <String>{...zone.quartiers};
  final name = zone.name
      .replaceAll(RegExp(r'^\s*zone\s*\d+\s*', caseSensitive: false), '')
      .split(RegExp(r'[—–\-/,()]'));

  for (final part in name) {
    final normalized = normalizeForZoneSearch(part);
    if (normalized.length >= 3 && normalized != 'zone') {
      terms.add(normalized);
    }
  }

  return terms.where((t) => normalizeForZoneSearch(t).length >= 3).toList();
}

/// Retourne la [DeliveryZone] dont un quartier ou nom de secteur apparaît dans
/// [address]. Le fallback sur le nom de zone permet la détection même si les
/// quartiers n'ont pas encore été renseignés dans Firestore.
DeliveryZone? detectZoneFromAddress(String address, List<DeliveryZone> zones) {
  if (address.length < 3) return null;
  final normalized = normalizeForZoneSearch(address);
  if (normalized.length < 3) return null;
  final compact = normalized.replaceAll(' ', '');

  for (final zone in zones) {
    final sorted = _zoneSearchTerms(zone)
        .map(normalizeForZoneSearch)
        .where((q) => q.length >= 3)
        .toSet()
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final q in sorted) {
      if (normalized.contains(q) || compact.contains(q.replaceAll(' ', ''))) {
        return zone;
      }
    }
  }

  return null;
}

