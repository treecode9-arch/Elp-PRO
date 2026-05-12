import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../models/enums.dart';

class AppConstants {
  AppConstants._();

  static const String appName = 'Express Logistics Pro';
  static const String appVersion = '1.0.0';

  // Firestore collections
  static const String adminsCollection = 'admins';
  static const String partenairesCollection = 'partenaires';
  static const String closeusesCollection = 'closeuses';
  static const String livreursCollection = 'livreurs';
  static const String gestionnaireStocksCollection = 'gestionnaires_stock';
  static const String secretairesCollection = 'secretaires';
  static const String commandesCollection = 'commandes';
  static const String zonesCollection = 'zones';
  static const String activityLogCollection = 'activity_log';
  static const String notificationsCollection = 'notifications';
  static const String produitsCollection = 'produits_catalogue';
  static const String mouvementsStockCollection = 'mouvements_stock';
  static const String partnerSettlementsCollection = 'partner_settlements';
  static const String stockLivreursCollection = 'stock_livreurs';
  static const String stockGestionnairesCollection = 'stock_gestionnaires';
  static const String demandesReapproCollection = 'demandes_reappro';

  /// All role-based collections (for auth lookup).
  static const List<String> roleCollections = [
    adminsCollection,
    partenairesCollection,
    closeusesCollection,
    livreursCollection,
    gestionnaireStocksCollection,
    secretairesCollection,
  ];

  /// Map a UserRole to its Firestore collection name.
  static String collectionForRole(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return adminsCollection;
      case UserRole.partenaire:
        return partenairesCollection;
      case UserRole.closeuse:
        return closeusesCollection;
      case UserRole.livreur:
        return livreursCollection;
      case UserRole.gestionnaireStock:
        return gestionnaireStocksCollection;
      case UserRole.secretaire:
        return secretairesCollection;
    }
  }

  // Business rules
  static const int maxSimultaneousCommands = 10;
  static const int maxOutOfZoneFailures = 2;
  static const int outOfZoneBlockHours = 24;
  static const int deliveryAlertMinutes = 180; // 3 hours
  static const int closeuseCancelMinutes = 15;
  static const int maxLoginAttempts = 5;
  static const int sessionExpirationDays = 30;
  static const int paginationPageSize = 20;

  // Password policy
  static const int minPasswordLength = 8;

  // African countries list
  static const List<String> paysAfrique = [
    'Afrique du Sud',
    'Algérie',
    'Angola',
    'Bénin',
    'Botswana',
    'Burkina Faso',
    'Burundi',
    'Cabo Verde',
    'Cameroun',
    'Centrafrique',
    'Comores',
    'Congo',
    'Côte d\'Ivoire',
    'Djibouti',
    'Égypte',
    'Érythrée',
    'Eswatini',
    'Éthiopie',
    'Gabon',
    'Gambie',
    'Ghana',
    'Guinée',
    'Kenya',
    'Lesotho',
    'Liberia',
    'Libye',
    'Madagascar',
    'Malawi',
    'Mali',
    'Maroc',
    'Maurice',
    'Mauritanie',
    'Mozambique',
    'Namibie',
    'Niger',
    'Nigeria',
    'Ouganda',
    'RD Congo',
    'Rwanda',
    'São Tomé-et-Príncipe',
    'Sénégal',
    'Seychelles',
    'Sierra Leone',
    'Somalie',
    'Soudan',
    'Soudan du Sud',
    'Tanzanie',
    'Tchad',
    'Togo',
    'Tunisie',
    'Zambie',
    'Zimbabwe',
  ];

  // Country name → ISO code mapping (for countries with delivery zones)
  static const Map<String, String> paysIsoCode = {
    'Sénégal': 'SN',
    'Guinée': 'GN',
  };

  /// Returns the ISO code for a country name, or 'SN' as default.
  static String countryCodeFromName(String? name) {
    if (name == null) return 'SN';
    return paysIsoCode[name] ?? 'SN';
  }

  /// Returns the currency for a country code.
  static String currencyForCountry(String countryCode) {
    switch (countryCode) {
      case 'GN': return 'GNF';
      default: return 'FCFA';
    }
  }

  // Geolocation
  static const int livreurLocationUpdateSeconds = 60;

  // Google Maps — chargée depuis .env (GOOGLE_API_KEY)
  static String get googleMapsApiKey => dotenv.env['GOOGLE_API_KEY'] ?? '';
}

class AppColors {
  AppColors._();

  // Primary — iOS system blue
  static const Color primary = Color(0xFF007AFF);
  static const Color primaryLight = Color(0xFF4DA2FF);
  static const Color primaryDark = Color(0xFF0055D4);

  // Status colors — iOS-inspired
  static const Color enAttente = Color(0xFF8E8E93); // systemGrey
  static const Color priseEnCharge = Color(0xFF007AFF); // systemBlue
  static const Color enCours = Color(0xFFFF9500); // systemOrange
  static const Color enAttentePaiementStatus = Color(0xFF5856D6); // systemPurple
  static const Color livree = Color(0xFF34C759); // systemGreen
  static const Color tentativeEchouee = Color(0xFFFF3B30); // systemRed
  static const Color refusee = Color(0xFFE85D04); // deepOrange - distinct from échouée
  static const Color retournee = Color(0xFF1C1C1E); // systemGrey6 dark
  static const Color reporte = Color(0xFFFFCC00); // systemYellow
  static const Color annulee = Color(0xFF636366); // systemGrey2

  // Payment colors
  static const Color nonApplicable = Color(0xFF8E8E93);
  static const Color enAttentePaiement = Color(0xFFFF9500);
  static const Color paye = Color(0xFF34C759);
  static const Color remis = Color(0xFF007AFF);

  // General — iOS grouped background palette
  static const Color background = Color(0xFFF2F2F7); // systemGroupedBackground
  static const Color secondaryBackground = Color(0xFFFFFFFF); // secondarySystemGroupedBackground
  static const Color surface = Colors.white;
  static const Color error = Color(0xFFFF3B30); // systemRed
  static const Color success = Color(0xFF34C759); // systemGreen
  static const Color warning = Color(0xFFFF9500); // systemOrange

  // iOS semantic grays
  static const Color label = Color(0xFF000000);
  static const Color secondaryLabel = Color(0xFF3C3C43);
  static const Color tertiaryLabel = Color(0xFF636366);
  static const Color quaternaryLabel = Color(0xFFAEAEB2);
  static const Color separator = Color(0xFFC6C6C8);
  static const Color opaqueSeparator = Color(0xFFC6C6C8);
  static const Color fill = Color(0xFFE5E5EA);
  static const Color secondaryFill = Color(0xFFF2F2F7);
}
