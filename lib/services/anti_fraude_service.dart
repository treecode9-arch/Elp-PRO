import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../config/app_constants.dart';
import '../models/enums.dart';
import '../models/user.dart';
import 'notification_service.dart';

// Logs uniquement en mode debug
void _log(String message) {
  if (kDebugMode) {
    debugPrint(message);
  }
}

class AntiFraudeService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final NotificationService _notificationService = NotificationService();

  // Collections
  static const String _livreursCollection = 'livreurs';
  static const String _usersCollection = 'users';
  
  // Cycle anti-fraude
  // - Toutes les 2 prises dans le cycle (2, 4) → 7 min d'attente
  // - 5e prise du cycle → 30 min d'attente, puis le cycle se réinitialise
  // - Aucune limite sur le nombre total de commandes simultanées
  static const int _intervalle7min = 2;       // 7 min toutes les 2 prises
  static const int _delai1Minutes = 7;
  static const int _cycleSize = 5;            // 5e prise = 30 min, fin du cycle
  static const int _delai2Minutes = 30;

  // Raisons d'indisponibilité qui permettent une relance (Catégorie A)
  static const List<FailureReason> raisonsAvecRelance = [
    FailureReason.decrochePas,
    FailureReason.injoignable,
    FailureReason.clientIndisponible,
    FailureReason.reporte,
  ];

  // Raisons d'annulation définitive (Catégorie B)
  static const List<FailureReason> raisonsAnnulationDefinitive = [
    FailureReason.refusClient,
    FailureReason.produitCasse,
    FailureReason.produitEndommage,
  ];

  /// Récupère le document livreur (cherche dans 'livreurs' puis 'users')
  Future<DocumentSnapshot<Map<String, dynamic>>?> _getLivreurDoc(String livreurId) async {
    var doc = await _firestore.collection(_livreursCollection).doc(livreurId).get();
    if (doc.exists) {
      _log('📍 [ANTI-FRAUDE] Livreur trouvé dans collection "livreurs"');
      return doc;
    }
    
    doc = await _firestore.collection(_usersCollection).doc(livreurId).get();
    if (doc.exists) {
      _log('📍 [ANTI-FRAUDE] Livreur trouvé dans collection "users"');
      return doc;
    }
    
    _log('❌ [ANTI-FRAUDE] Livreur non trouvé dans "livreurs" ni "users"');
    return null;
  }

  /// Met à jour le document livreur dans la bonne collection
  Future<void> _updateLivreurDoc(String livreurId, Map<String, dynamic> data) async {
    var doc = await _firestore.collection(_livreursCollection).doc(livreurId).get();
    if (doc.exists) {
      await _firestore.collection(_livreursCollection).doc(livreurId).update(data);
      return;
    }
    
    await _firestore.collection(_usersCollection).doc(livreurId).update(data);
  }

  /// Vérifie si une raison permet une relance
  bool permettRelance(FailureReason raison) {
    return raisonsAvecRelance.contains(raison);
  }

  /// Vérifie si une raison est une annulation définitive
  bool estAnnulationDefinitive(FailureReason raison) {
    return raisonsAnnulationDefinitive.contains(raison);
  }

  /// Enregistre un marquage "Indisponible" (sans blocage)
  Future<void> enregistrerIndisponible({
    required String livreurId,
    required String commandeId,
    required FailureReason raison,
  }) async {
    _log('═══════════════════════════════════════════════════════════');
    _log('🔍 [ANTI-FRAUDE] Enregistrement Indisponible');
    _log('   Livreur: $livreurId');
    _log('   Commande: $commandeId');
    _log('   Raison: ${raison.label}');
    _log('   ⚠️ BLOCAGE DÉSACTIVÉ - Aucun blocage ne sera appliqué');
    _log('═══════════════════════════════════════════════════════════\n');
  }

  Future<void> _bloquerLivreur(String livreurId, List<String> commandesBloquantes) async {
    _log('🔒 [ANTI-FRAUDE] BLOCAGE livreur $livreurId - ${commandesBloquantes.length} commandes bloquantes');
    _log('📋 [ANTI-FRAUDE] Commandes bloquantes: ${commandesBloquantes.join(", ")}');
    
    await _updateLivreurDoc(livreurId, {
      'capaciteBloquee': true,
      'commandesBloquantes': commandesBloquantes,
      'dateDeblocage': Timestamp.fromDate(DateTime.now()),
    });

    _log('✅ [ANTI-FRAUDE] Blocage enregistré dans Firestore');

    await _notificationService.sendNotification(
      userId: livreurId,
      title: '⚠️ Capacité bloquée',
      body: 'Vous avez marqué 4 commandes comme indisponibles. Livrez les commandes restantes pour débloquer votre capacité.',
      type: 'capacite_bloquee',
      data: {},
    );

    _log('📧 [ANTI-FRAUDE] Notification envoyée au livreur');
    await _notifierAdmins(livreurId);
  }

  Future<void> verifierDeblocageApresLivraison({
    required String livreurId,
    required String commandeId,
  }) async {
    _log('📦 [ANTI-FRAUDE] Vérification déblocage après livraison - Livreur: $livreurId, Commande: $commandeId');
    
    final livreurDoc = await _getLivreurDoc(livreurId);
    if (livreurDoc == null || !livreurDoc.exists) {
      _log('❌ [ANTI-FRAUDE] Livreur $livreurId introuvable');
      return;
    }

    final livreur = AppUser.fromFirestore(livreurDoc);

    if (!livreur.capaciteBloquee) {
      _log('✅ [ANTI-FRAUDE] Livreur non bloqué - Aucune action');
      return;
    }

    _log('🔍 [ANTI-FRAUDE] Livreur bloqué - Commandes bloquantes: ${livreur.commandesBloquantes.join(", ")}');

    final nouvellesCommandesBloquantes = List<String>.from(livreur.commandesBloquantes)
      ..remove(commandeId);

    _log('📊 [ANTI-FRAUDE] Commandes restantes: ${nouvellesCommandesBloquantes.length}');

    if (nouvellesCommandesBloquantes.isEmpty) {
      _log('🎉 [ANTI-FRAUDE] Toutes les commandes livrées - DÉBLOCAGE');
      await _debloquerLivreur(livreurId);
    } else {
      _log('⏳ [ANTI-FRAUDE] ${nouvellesCommandesBloquantes.length} commande(s) restante(s) - Mise à jour liste');
      await _updateLivreurDoc(livreurId, {
        'commandesBloquantes': nouvellesCommandesBloquantes,
      });
    }
  }

  Future<void> verifierDeblocageApresAnnulation({
    required String livreurId,
    required String commandeId,
  }) async {
    _log('🗑️ [ANTI-FRAUDE] Vérification déblocage après annulation - Livreur: $livreurId, Commande: $commandeId');
    
    final livreurDoc = await _getLivreurDoc(livreurId);
    if (livreurDoc == null || !livreurDoc.exists) {
      _log('❌ [ANTI-FRAUDE] Livreur $livreurId introuvable');
      return;
    }

    final livreur = AppUser.fromFirestore(livreurDoc);

    if (!livreur.capaciteBloquee) {
      _log('✅ [ANTI-FRAUDE] Livreur non bloqué - Aucune action');
      return;
    }

    if (!livreur.commandesBloquantes.contains(commandeId)) {
      _log('⏭️ [ANTI-FRAUDE] Commande $commandeId non dans la liste bloquante - Aucune action');
      return;
    }

    _log('🔍 [ANTI-FRAUDE] Commande dans liste bloquante - Retrait');

    final nouvellesCommandesBloquantes = List<String>.from(livreur.commandesBloquantes)
      ..remove(commandeId);

    _log('📊 [ANTI-FRAUDE] Commandes restantes: ${nouvellesCommandesBloquantes.length}');

    if (nouvellesCommandesBloquantes.isEmpty) {
      _log('🎉 [ANTI-FRAUDE] Toutes les commandes traitées - DÉBLOCAGE');
      await _debloquerLivreur(livreurId);
    } else {
      _log('⏳ [ANTI-FRAUDE] ${nouvellesCommandesBloquantes.length} commande(s) restante(s) - Mise à jour liste');
      await _updateLivreurDoc(livreurId, {
        'commandesBloquantes': nouvellesCommandesBloquantes,
      });
    }
  }

  Future<void> _debloquerLivreur(String livreurId) async {
    _log('🔓 [ANTI-FRAUDE] DÉBLOCAGE livreur $livreurId');
    
    await _updateLivreurDoc(livreurId, {
      'capaciteBloquee': false,
      'commandesBloquantes': [],
      'dateDeblocage': null,
    });

    _log('✅ [ANTI-FRAUDE] Déblocage enregistré dans Firestore');

    await _notificationService.sendNotification(
      userId: livreurId,
      title: '✅ Capacité débloquée',
      body: 'Félicitations ! Votre capacité est débloquée. Vous pouvez prendre de nouvelles commandes.',
      type: 'capacite_debloquee',
      data: {},
    );

    _log('📧 [ANTI-FRAUDE] Notification envoyée au livreur');
    await _notifierAdminsDeblocage(livreurId);
  }

  /// Vérifie si le livreur est en période d'attente
  bool _estEnAttente(AppUser livreur) {
    if (livreur.debutAttente == null || livreur.dureeAttenteMinutes == null) {
      return false;
    }
    
    final maintenant = DateTime.now();
    final finAttente = livreur.debutAttente!.add(Duration(minutes: livreur.dureeAttenteMinutes!));
    
    return maintenant.isBefore(finAttente);
  }
  
  /// Calcule le temps restant d'attente (en minutes)
  int? _tempsRestantMinutes(AppUser livreur) {
    if (!_estEnAttente(livreur)) return null;
    
    final maintenant = DateTime.now();
    final finAttente = livreur.debutAttente!.add(Duration(minutes: livreur.dureeAttenteMinutes!));
    final difference = finAttente.difference(maintenant);
    
    return difference.inMinutes > 0 ? difference.inMinutes : 0;
  }
  
  /// Enregistre la prise d'une commande et applique la règle du cycle.
  ///
  /// Cycle = compteur incrémental indépendant du nombre de commandes livrées.
  /// Le compteur ne se réinitialise QUE lorsque la période d'attente longue
  /// (30 min) arrive à expiration (voir [peutPrendreCommande]).
  ///
  ///   Prise 1 → pas d'attente
  ///   Prise 2 → 7 min d'attente
  ///   Prise 3 → pas d'attente
  ///   Prise 4 → 7 min d'attente
  ///   Prise 5 → 30 min d'attente, puis le cycle reprend à 0
  Future<void> enregistrerPriseCommande(String livreurId) async {
    _log('\n═══════════════════════════════════════════════════════════');
    _log('📦 [ANTI-FRAUDE] Enregistrement prise de commande');
    _log('   Livreur: $livreurId');

    final livreurDoc = await _getLivreurDoc(livreurId);
    if (livreurDoc == null || !livreurDoc.exists) {
      _log('❌ [ANTI-FRAUDE] Livreur $livreurId introuvable');
      _log('═══════════════════════════════════════════════════════════\n');
      return;
    }

    final livreur = AppUser.fromFirestore(livreurDoc);

    // Compteur de cycle: incrémente à chaque prise.
    final nouveauCompteur = livreur.nbCommandesPriseCycle + 1;
    DateTime? nouveauDebutAttente;
    int? nouvelleDureeAttente;

    _log('   Compteur du cycle: ${livreur.nbCommandesPriseCycle} → $nouveauCompteur');

    if (nouveauCompteur == _cycleSize) {
      // Fin de cycle (5e prise) → 30 min d'attente.
      // Le compteur sera remis à 0 à la fin de cette attente, dans
      // [peutPrendreCommande].
      _log('   🛑 5e prise du cycle → attente longue de $_delai2Minutes minutes');
      nouveauDebutAttente = DateTime.now();
      nouvelleDureeAttente = _delai2Minutes;

      unawaited(_notificationService.sendNotification(
        userId: livreurId,
        title: '⚠️ Pause obligatoire',
        body: 'Vous avez pris 5 commandes. Veuillez attendre $_delai2Minutes minutes avant la prochaine commande.',
        type: 'temps_attente_actif',
        data: {},
      ));
    } else if (nouveauCompteur % _intervalle7min == 0) {
      // Toutes les 2 prises (2, 4) → 7 min d'attente.
      _log('   ⏱️  Prise paire → attente courte de $_delai1Minutes minutes');
      nouveauDebutAttente = DateTime.now();
      nouvelleDureeAttente = _delai1Minutes;

      unawaited(_notificationService.sendNotification(
        userId: livreurId,
        title: '⏱️ Temps d\'attente',
        body: 'Veuillez attendre $_delai1Minutes minutes avant la prochaine commande.',
        type: 'temps_attente_actif',
        data: {},
      ));
    } else {
      _log('   ✅ Prise libre, pas d\'attente');
    }

    await _updateLivreurDoc(livreurId, {
      'nbCommandesPriseCycle': nouveauCompteur,
      'debutAttente': nouveauDebutAttente != null ? Timestamp.fromDate(nouveauDebutAttente) : null,
      'dureeAttenteMinutes': nouvelleDureeAttente,
    });

    _log('✅ [ANTI-FRAUDE] Enregistrement terminé');
    _log('═══════════════════════════════════════════════════════════\n');
  }
  
  /// Décrémente le compteur du cycle (libère une place) lorsqu'une commande
  /// est livrée ou annulée. Le compteur ne descend jamais sous 0.
  /// N'affecte pas la période d'attente en cours: elle expire selon sa durée.
  Future<void> decrementerCompteurCycle(String livreurId) async {
    _log('\n═══════════════════════════════════════════════════════════');
    _log('➖ [ANTI-FRAUDE] Décrément du compteur (livraison/annulation)');
    _log('   Livreur: $livreurId');

    final livreurDoc = await _getLivreurDoc(livreurId);
    if (livreurDoc == null || !livreurDoc.exists) {
      _log('❌ [ANTI-FRAUDE] Livreur $livreurId introuvable');
      _log('═══════════════════════════════════════════════════════════\n');
      return;
    }

    final livreur = AppUser.fromFirestore(livreurDoc);
    final ancien = livreur.nbCommandesPriseCycle;
    if (ancien <= 0) {
      _log('   Compteur déjà à 0, rien à faire');
      _log('═══════════════════════════════════════════════════════════\n');
      return;
    }

    final nouveau = ancien - 1;
    _log('   Compteur du cycle: $ancien → $nouveau');

    await _updateLivreurDoc(livreurId, {
      'nbCommandesPriseCycle': nouveau,
    });

    _log('✅ [ANTI-FRAUDE] Décrément terminé');
    _log('═══════════════════════════════════════════════════════════\n');
  }

  /// Réinitialise le cycle de commandes et la période d'attente
  Future<void> reinitialiserCycle(String livreurId) async {
    _log('\n═══════════════════════════════════════════════════════════');
    _log('🔄 [ANTI-FRAUDE] Réinitialisation du cycle');
    _log('   Livreur: $livreurId');
    
    await _updateLivreurDoc(livreurId, {
      'nbCommandesPriseCycle': 0,
      'debutAttente': null,
      'dureeAttenteMinutes': null,
    });
    
    _log('✅ [ANTI-FRAUDE] Cycle réinitialisé');
    _log('═══════════════════════════════════════════════════════════\n');
  }
  
  Future<bool> peutPrendreCommande(String livreurId) async {
    _log('\n═══════════════════════════════════════════════════════════');
    _log('🔍 [ANTI-FRAUDE] Vérification capacité');
    _log('   Livreur: $livreurId');

    try {
      final livreurDoc = await _getLivreurDoc(livreurId);
      if (livreurDoc == null || !livreurDoc.exists) {
        _log('❌ [ANTI-FRAUDE] Livreur $livreurId introuvable dans Firestore');
        _log('   ➜ RÉSULTAT: Autorisation par défaut (pas de blocage anti-fraude)');
        _log('═══════════════════════════════════════════════════════════\n');
        return true;
      }

      final livreur = AppUser.fromFirestore(livreurDoc);
      _log('   Nom: ${livreur.displayName}');
      _log('   Compteur du cycle: ${livreur.nbCommandesPriseCycle}');

      // En période d'attente → bloquer
      if (_estEnAttente(livreur)) {
        final tempsRestant = _tempsRestantMinutes(livreur);
        _log('\n⏱️ [ANTI-FRAUDE] EN PÉRIODE D\'ATTENTE');
        _log('   Temps restant: ${tempsRestant} minute(s)');
        _log('   ➜ RÉSULTAT: Ne peut PAS prendre de commande');
        _log('═══════════════════════════════════════════════════════════\n');
        return false;
      }

      // Période d'attente expirée: nettoyer l'état.
      // IMPORTANT: on `await` pour éviter une race avec `enregistrerPriseCommande`
      // qui s'exécute juste après dans `takeCommande`.
      // - Si l'attente était de 30 min (fin de cycle) → reset complet (compteur à 0).
      // - Si l'attente était de 7 min (intracycle) → on conserve le compteur,
      //   on efface seulement les champs d'attente.
      if (livreur.debutAttente != null && !_estEnAttente(livreur)) {
        if (livreur.dureeAttenteMinutes == _delai2Minutes) {
          _log('\n🔄 [ANTI-FRAUDE] Fin du cycle (30 min) - Réinitialisation complète');
          await reinitialiserCycle(livreurId);
        } else {
          _log('\n🔄 [ANTI-FRAUDE] Fin attente courte (7 min) - Le cycle continue');
          await _updateLivreurDoc(livreurId, {
            'debutAttente': null,
            'dureeAttenteMinutes': null,
          });
        }
      }

      // Aucune limite sur le nombre de commandes simultanées.
      _log('   ➜ RÉSULTAT: Peut prendre une commande');
      _log('═══════════════════════════════════════════════════════════\n');
      return true;
    } catch (e, stackTrace) {
      _log('❌ [ANTI-FRAUDE] ERREUR lors de la vérification de capacité');
      _log('   Erreur: $e');
      _log('   StackTrace: $stackTrace');
      _log('   ➜ RÉSULTAT: Autorisation par défaut (erreur)');
      _log('═══════════════════════════════════════════════════════════\n');
      return true;
    }
  }
  
  /// Récupère les informations sur le temps d'attente
  Future<Map<String, dynamic>> getTempsAttenteInfo(String livreurId) async {
    final livreurDoc = await _getLivreurDoc(livreurId);
    if (livreurDoc == null || !livreurDoc.exists) {
      return {
        'enAttente': false,
        'tempsRestantMinutes': 0,
        'nbCommandesCycle': 0,
      };
    }
    
    final livreur = AppUser.fromFirestore(livreurDoc);
    final enAttente = _estEnAttente(livreur);
    final tempsRestant = _tempsRestantMinutes(livreur);
    
    return {
      'enAttente': enAttente,
      'tempsRestantMinutes': tempsRestant ?? 0,
      'nbCommandesCycle': livreur.nbCommandesPriseCycle,
      'dureeTotaleMinutes': livreur.dureeAttenteMinutes ?? 0,
    };
  }

  Future<Map<String, int>> getCapaciteInfo(String livreurId) async {
    final livreurDoc = await _getLivreurDoc(livreurId);
    if (livreurDoc == null || !livreurDoc.exists) {
      return {'actives': 0, 'max': AppConstants.maxSimultaneousCommands, 'bloquee': 0};
    }

    final livreur = AppUser.fromFirestore(livreurDoc);

    final commandesActives = await _firestore
        .collection('commandes')
        .where('livreurId', isEqualTo: livreurId)
        .where('status', whereIn: [
          CommandeStatus.priseEnCharge.firestoreValue,
          CommandeStatus.enCours.firestoreValue,
        ])
        .get();

    return {
      'actives': commandesActives.docs.length,
      'max': AppConstants.maxSimultaneousCommands,
      'bloquee': 0,
    };
  }

  Future<void> _notifierAdmins(String livreurId) async {
    final livreurDoc = await _getLivreurDoc(livreurId);
    if (livreurDoc == null || !livreurDoc.exists) return;

    final livreur = AppUser.fromFirestore(livreurDoc);

    final admins = await _firestore
        .collection('users')
        .where('role', isEqualTo: UserRole.admin.name)
        .get();

    for (var adminDoc in admins.docs) {
      await _notificationService.sendNotification(
        userId: adminDoc.id,
        title: '⚠️ Livreur bloqué',
        body: 'Le livreur ${livreur.displayName} a été bloqué pour 4 marquages "Indisponible".',
        type: 'livreur_bloque',
        data: {
          'livreurId': livreurId,
        },
      );
    }
  }

  Future<void> _notifierAdminsDeblocage(String livreurId) async {
    final livreurDoc = await _getLivreurDoc(livreurId);
    if (livreurDoc == null || !livreurDoc.exists) return;

    final livreur = AppUser.fromFirestore(livreurDoc);

    final admins = await _firestore
        .collection('users')
        .where('role', isEqualTo: UserRole.admin.name)
        .get();

    for (var adminDoc in admins.docs) {
      await _notificationService.sendNotification(
        userId: adminDoc.id,
        title: '✅ Livreur débloqué',
        body: 'Le livreur ${livreur.displayName} a été débloqué après avoir livré toutes ses commandes.',
        type: 'livreur_debloque',
        data: {
          'livreurId': livreurId,
        },
      );
    }
  }
}
