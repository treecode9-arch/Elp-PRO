import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/firestore_parsers.dart';
import 'enums.dart';


class AppUser {
  final String id;
  final String email;
  final String phone;
  final String displayName;
  final UserRole role;
  final String? partenaireId;
  final List<String> partenaireIds;
  final List<String> partenaireActifIds;
  final bool isActive;
  final bool isAvailable;
  final List<String> zones;
  final String? fcmToken;
  final List<String> fcmTokens;
  final DateTime? assignedAt;
  final String? assignedBy;
  final DateTime createdAt;
  final String createdBy;
  final DateTime? lastLogin;
  final int failedLoginAttempts;
  final bool isLocked;
  final String? photoUrl;
  final String? pays;
  final bool capaciteBloquee;
  final List<String> commandesBloquantes;
  final DateTime? dateDeblocage;
  final int nbCommandesPriseCycle;
  final DateTime? debutAttente;
  final int? dureeAttenteMinutes;

  AppUser({
    required this.id,
    required this.email,
    required this.phone,
    required this.displayName,
    required this.role,
    this.partenaireId,
    this.partenaireIds = const [],
    this.partenaireActifIds = const [],
    this.isActive = true,
    this.isAvailable = false,
    this.zones = const [],
    this.fcmToken,
    this.fcmTokens = const [],
    this.assignedAt,
    this.assignedBy,
    required this.createdAt,
    required this.createdBy,
    this.lastLogin,
    this.failedLoginAttempts = 0,
    this.isLocked = false,
    this.photoUrl,
    this.pays,
    this.capaciteBloquee = false,
    this.commandesBloquantes = const [],
    this.dateDeblocage,
    this.nbCommandesPriseCycle = 0,
    this.debutAttente,
    this.dureeAttenteMinutes,
  });

  factory AppUser.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final legacyPartenaireId = data['partenaireId'] as String?;
    final rawIds = data['partenaireIds'];
    final ids = rawIds is List
        ? rawIds.map((e) => e.toString()).toList()
        : <String>[];
    final normalizedIds = {
      ...ids.where((e) => e.trim().isNotEmpty),
      if (legacyPartenaireId != null && legacyPartenaireId.trim().isNotEmpty)
        legacyPartenaireId,
    }.toList();
    final parsedFcmTokens = _parseFcmTokens(data);
    return AppUser(
      id: doc.id,
      email: data['email'] ?? '',
      phone: data['phone'] ?? '',
      displayName: data['displayName'] ?? '',
      role: UserRole.values.firstWhere(
        (e) => e.name == data['role'],
        orElse: () => UserRole.livreur,
      ),
      partenaireId: legacyPartenaireId,
      partenaireIds: normalizedIds,
      partenaireActifIds: _parseActifIds(data),
      isActive: data['isActive'] ?? true,
      isAvailable: data['isAvailable'] ?? false,
      zones: List<String>.from(data['zones'] ?? []),
      fcmToken: parsedFcmTokens.isNotEmpty ? parsedFcmTokens.first : null,
      fcmTokens: parsedFcmTokens,
      assignedAt: (data['assignedAt'] as Timestamp?)?.toDate(),
      assignedBy: data['assignedBy'],
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      createdBy: data['createdBy'] ?? '',
      lastLogin: (data['lastLogin'] as Timestamp?)?.toDate(),
      failedLoginAttempts: parseFirestoreInt(data['failedLoginAttempts']),

      isLocked: data['isLocked'] ?? false,
      photoUrl: data['photoUrl'],
      pays: data['pays'],
      capaciteBloquee: data['capaciteBloquee'] ?? false,
      commandesBloquantes: List<String>.from(data['commandesBloquantes'] ?? []),
      dateDeblocage: (data['dateDeblocage'] as Timestamp?)?.toDate(),
      nbCommandesPriseCycle: parseFirestoreInt(data['nbCommandesPriseCycle']),
      debutAttente: (data['debutAttente'] as Timestamp?)?.toDate(),
      dureeAttenteMinutes: data['dureeAttenteMinutes'] as int?,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'email': email,
      'phone': phone,
      'displayName': displayName,
      'role': role.name,
      'partenaireId': partenaireId,
      'partenaireIds': partenaireIds,
      'partenaireActifIds': partenaireActifIds,
      // Keep legacy field for backward compat
      'partenaireActifId': partenaireActifIds.isNotEmpty ? partenaireActifIds.first : null,
      'isActive': isActive,
      'isAvailable': isAvailable,
      'zones': zones,
      'fcmToken': fcmTokens.isNotEmpty ? fcmTokens.first : fcmToken,
      'fcmTokens': fcmTokens,
      'assignedAt': assignedAt != null ? Timestamp.fromDate(assignedAt!) : null,
      'assignedBy': assignedBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'createdBy': createdBy,
      'lastLogin': lastLogin != null ? Timestamp.fromDate(lastLogin!) : null,
      'failedLoginAttempts': failedLoginAttempts,
      'isLocked': isLocked,
      'photoUrl': photoUrl,
      'pays': pays,
      'capaciteBloquee': capaciteBloquee,
      'commandesBloquantes': commandesBloquantes,
      'dateDeblocage': dateDeblocage != null ? Timestamp.fromDate(dateDeblocage!) : null,
      'nbCommandesPriseCycle': nbCommandesPriseCycle,
      'debutAttente': debutAttente != null ? Timestamp.fromDate(debutAttente!) : null,
      'dureeAttenteMinutes': dureeAttenteMinutes,
    };
  }

  AppUser copyWith({
    String? displayName,
    String? phone,
    String? email,
    String? partenaireId,
    List<String>? partenaireIds,
    List<String>? partenaireActifIds,
    bool? isActive,
    bool? isAvailable,
    List<String>? zones,
    String? fcmToken,
    List<String>? fcmTokens,
    DateTime? assignedAt,
    String? assignedBy,
    DateTime? lastLogin,
    int? failedLoginAttempts,
    bool? isLocked,
    String? photoUrl,
    String? pays,
    bool? capaciteBloquee,
    List<String>? commandesBloquantes,
    DateTime? dateDeblocage,
    int? nbCommandesPriseCycle,
    DateTime? debutAttente,
    int? dureeAttenteMinutes,
  }) {
    return AppUser(
      id: id,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      displayName: displayName ?? this.displayName,
      role: role,
      partenaireId: partenaireId ?? this.partenaireId,
      partenaireIds: partenaireIds ?? this.partenaireIds,
      partenaireActifIds: partenaireActifIds ?? this.partenaireActifIds,
      isActive: isActive ?? this.isActive,
      isAvailable: isAvailable ?? this.isAvailable,
      zones: zones ?? this.zones,
      fcmToken:
          fcmTokens != null
              ? (fcmTokens.isNotEmpty ? fcmTokens.first : null)
              : fcmToken ?? this.fcmToken,
      fcmTokens: fcmTokens ?? this.fcmTokens,
      assignedAt: assignedAt ?? this.assignedAt,
      assignedBy: assignedBy ?? this.assignedBy,
      createdAt: createdAt,
      createdBy: createdBy,
      lastLogin: lastLogin ?? this.lastLogin,
      failedLoginAttempts: failedLoginAttempts ?? this.failedLoginAttempts,
      isLocked: isLocked ?? this.isLocked,
      photoUrl: photoUrl ?? this.photoUrl,
      pays: pays ?? this.pays,
      capaciteBloquee: capaciteBloquee ?? this.capaciteBloquee,
      commandesBloquantes: commandesBloquantes ?? this.commandesBloquantes,
      dateDeblocage: dateDeblocage ?? this.dateDeblocage,
      nbCommandesPriseCycle: nbCommandesPriseCycle ?? this.nbCommandesPriseCycle,
      debutAttente: debutAttente ?? this.debutAttente,
      dureeAttenteMinutes: dureeAttenteMinutes ?? this.dureeAttenteMinutes,
    );
  }
}

List<String> _parseActifIds(Map<String, dynamic> data) {
  // New field: partenaireActifIds (list)
  final rawActifIds = data['partenaireActifIds'];
  if (rawActifIds is List && rawActifIds.isNotEmpty) {
    return rawActifIds.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList();
  }
  // Legacy field: partenaireActifId (single string)
  final legacyActifId = data['partenaireActifId'] as String?;
  if (legacyActifId != null && legacyActifId.trim().isNotEmpty) {
    return [legacyActifId];
  }
  return const [];
}

List<String> _parseFcmTokens(Map<String, dynamic> data) {
  final rawTokens = data['fcmTokens'];
  if (rawTokens is List) {
    return rawTokens
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
  }
  final legacyToken = data['fcmToken'] as String?;
  if (legacyToken != null && legacyToken.trim().isNotEmpty) {
    return [legacyToken.trim()];
  }
  return const [];
}
