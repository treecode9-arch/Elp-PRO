# Système Anti-Fraude pour Livreurs

## Vue d'ensemble

Le système anti-fraude empêche les livreurs de marquer trop de commandes comme "Indisponible" avec des raisons permettant une relance. Ce système protège contre les abus tout en permettant aux livreurs honnêtes de continuer à travailler normalement.

## Fonctionnement

### Catégories de raisons d'indisponibilité

#### **Catégorie A : Raisons permettant relance** (comptent pour le système anti-fraude)
- **Décroche pas** : Le client n'a pas répondu au téléphone
- **Injoignable** : Téléphone éteint ou hors réseau
- **Client indisponible** : Client absent ou occupé
- **Reporté** : Client demande une livraison plus tard

#### **Catégorie B : Raisons d'annulation définitive** (NE comptent PAS)
- **Refus client** : Client refuse la commande → Statut "Refusée"
- **Produit cassé** : Produit endommagé pendant transport → Statut "Retournée"
- **Produit endommagé** : Produit défectueux → Statut "Retournée"

### Règles de blocage

1. **Compteur journalier** : Le système compte les marquages "Indisponible" avec raisons de Catégorie A dans les dernières 24 heures

2. **Seuil de blocage** : Si un livreur marque **4 commandes** avec raisons de Catégorie A dans la même journée :
   - Sa capacité est **bloquée à 2/2**
   - Il ne peut plus prendre de nouvelles commandes
   - Un badge rouge avec cadenas s'affiche
   - Notifications envoyées au livreur et aux admins

3. **Déblocage** : Pour débloquer sa capacité, le livreur doit livrer **toutes les commandes restantes** parmi celles qui ont causé le blocage :
   - Si 0 annulation définitive → doit livrer 4/4 commandes
   - Si 1 annulation définitive → doit livrer 3/3 commandes
   - Si 2 annulations définitives → doit livrer 2/2 commandes
   - Si 3 annulations définitives → doit livrer 1/1 commande
   - Si 4 annulations définitives → débloqué automatiquement (0/0)

## Exemples de scénarios

### Scénario 1 : Livreur honnête
```
Jour 1 - Matin :
- Marque 2 commandes "Indisponible - Client absent"
- Compteur : 2/4 ✅ Pas de blocage

Jour 1 - Après-midi :
- Livre 5 commandes avec succès
- Compteur reste à 2/4 ✅ Pas de blocage
```

### Scénario 2 : Livreur fraudeur bloqué puis débloqué
```
Jour 1 - Matin :
- Marque "Indisponible - Client absent" → 1/4
- Marque "Indisponible - Injoignable" → 2/4
- Marque "Indisponible - Client indisponible" → 3/4
- Marque "Indisponible - Reporté" → 4/4
❌ BLOQUÉ : Capacité = 2/2

Jour 1 - Après-midi (livreur bloqué) :
- Livre commande A avec succès → 1/4 livraisons
- Livre commande B avec succès → 2/4 livraisons
- Livre commande C avec succès → 3/4 livraisons
- Livre commande D avec succès → 4/4 livraisons
✅ DÉBLOQUÉ : Capacité redevient normale (0/2)
```

### Scénario 3 : Blocage avec annulation définitive
```
Jour 1 - Matin :
- Marque 4 commandes "Indisponible" (Catégorie A)
❌ BLOQUÉ : Capacité = 2/2
- Doit livrer 4 commandes pour débloquer

Jour 1 - Après-midi :
- Livre commande A avec succès → 1/4
- Livre commande B avec succès → 2/4
- Livre commande C avec succès → 3/4
- Commande D : Client refuse définitivement → Marque "Refus client"
  → Cette commande est retirée du compteur
- Nouveau compteur : 3/3 ✅ DÉBLOQUÉ
```

## Interface utilisateur

### Badge de capacité

#### Normal (0/2)
```
┌─────────┐
│  0/2    │  Couleur : Bleu
└─────────┘
```

#### Limite atteinte (2/2)
```
┌─────────┐
│  2/2    │  Couleur : Orange
└─────────┘
```

#### Bloqué (2/2 🔒)
```
┌──────────┐
│ 🔒 2/2   │  Couleur : Rouge
└──────────┘
```
*Cliquer sur le badge affiche un dialogue explicatif*

### Notifications

#### Notification de blocage (Livreur)
```
⚠️ Capacité bloquée
Vous avez marqué 4 commandes comme indisponibles. 
Livrez les commandes restantes pour débloquer votre capacité.
```

#### Notification de blocage (Admin)
```
⚠️ Livreur bloqué
Le livreur [Nom] a été bloqué pour 4 marquages "Indisponible".
```

#### Notification de déblocage (Livreur)
```
✅ Capacité débloquée
Félicitations ! Votre capacité est débloquée. 
Vous pouvez prendre de nouvelles commandes.
```

#### Notification de déblocage (Admin)
```
✅ Livreur débloqué
Le livreur [Nom] a été débloqué après avoir livré toutes ses commandes.
```

## Implémentation technique

### Modèle de données (AppUser)

```dart
class AppUser {
  final bool capaciteBloquee;              // true si bloqué
  final List<String> commandesBloquantes;  // IDs des commandes à livrer
  final DateTime? dateDeblocage;           // Date du blocage
}
```

### Service anti-fraude

```dart
class AntiFraudeService {
  // Enregistre un marquage "Indisponible"
  Future<void> enregistrerIndisponible({
    required String livreurId,
    required String commandeId,
    required FailureReason raison,
  });

  // Vérifie et débloquer après livraison
  Future<void> verifierDeblocageApresLivraison({
    required String livreurId,
    required String commandeId,
  });

  // Vérifie et débloquer après annulation définitive
  Future<void> verifierDeblocageApresAnnulation({
    required String livreurId,
    required String commandeId,
  });

  // Vérifie si un livreur peut prendre une commande
  Future<bool> peutPrendreCommande(String livreurId);

  // Obtient les informations de capacité
  Future<Map<String, int>> getCapaciteInfo(String livreurId);
}
```

### Intégration dans CommandeService

```dart
// Lors du marquage "Indisponible"
await _antiFraudeService.enregistrerIndisponible(
  livreurId: commande.livreurId!,
  commandeId: commandeId,
  raison: failureReason,
);

// Lors d'une livraison réussie
await _antiFraudeService.verifierDeblocageApresLivraison(
  livreurId: commande.livreurId!,
  commandeId: commandeId,
);

// Lors d'une annulation définitive
await _antiFraudeService.verifierDeblocageApresAnnulation(
  livreurId: commande.livreurId!,
  commandeId: commandeId,
);

// Avant de prendre une commande
final peutPrendre = await _antiFraudeService.peutPrendreCommande(livreurId);
if (!peutPrendre) {
  throw StateError('Capacité bloquée...');
}
```

## Avantages du système

1. **Protection contre la fraude** : Empêche les livreurs de marquer systématiquement des commandes comme indisponibles
2. **Équitable** : Les annulations légitimes (refus client, produit cassé) ne comptent pas
3. **Transparent** : Le livreur voit clairement son statut et sait comment se débloquer
4. **Automatique** : Pas besoin d'intervention manuelle de l'admin
5. **Traçable** : Historique complet des actions pour audit

## Maintenance

### Réinitialisation manuelle (Admin)

Si nécessaire, un admin peut débloquer manuellement un livreur en modifiant directement dans Firestore :

```javascript
db.collection('users').doc(livreurId).update({
  capaciteBloquee: false,
  commandesBloquantes: [],
  dateDeblocage: null
});
```

### Monitoring

Les admins peuvent surveiller :
- Nombre de livreurs bloqués actuellement
- Historique des blocages/déblocages
- Livreurs avec le plus de marquages "Indisponible"

## Notes importantes

- Le compteur se réinitialise automatiquement après 24 heures
- Les commandes annulées définitivement sont automatiquement retirées du compteur de déblocage
- Un livreur bloqué peut toujours terminer ses commandes en cours
- Les notifications sont envoyées en temps réel via FCM
