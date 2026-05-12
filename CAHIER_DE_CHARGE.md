# 📋 CAHIER DE CHARGE — EXPRESS LOGISTICS PRO

## Application Mobile de Gestion de Livraisons Multi-Partenaires

**Version :** 1.0  
**Date :** 16 avril 2026  
**Plateforme :** Android & iOS (Flutter)

---

## 1. PRÉSENTATION DU PROJET

### 1.1 Contexte

Express Logistics Pro est une application mobile de gestion logistique permettant à plusieurs partenaires (e-commerce, boutiques) de gérer leurs commandes, closeuses et livreurs depuis une plateforme unique, avec suivi en temps réel.

### 1.2 Objectifs

- Centraliser la création et le suivi des commandes
- Fournir un suivi en temps réel des livraisons
- Automatiser la répartition et le contrôle des livraisons par zone
- Offrir une traçabilité complète de chaque commande
- Gérer les paiements et la réconciliation financière
- Permettre une exploitation multi-partenaire cloisonnée

### 1.3 Utilisateurs cibles

| Rôle           | Description                                                                                                                                           |
| -------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Admin**      | Superviseur global de la plateforme. Crée tous les utilisateurs, assigne les closeuses et livreurs aux partenaires, gère l'ensemble de la plateforme. |
| **Partenaire** | Entreprise cliente qui consulte ses commandes, ses closeuses et ses livreurs (lecture seule sur les équipes).                                         |
| **Closeuse**   | Opératrice de confirmation : contacte le client et crée la commande.                                                                                  |
| **Livreur**    | Effectue la livraison physique au client final.                                                                                                       |

---

## 2. AUTHENTIFICATION & GESTION DES ACCÈS

### 2.1 Connexion

- Connexion par **email ou numéro de téléphone** + mot de passe
- Redirection automatique vers le dashboard correspondant au rôle
- **Mot de passe oublié** : réinitialisation par email ou SMS (OTP)
- **Session persistante** avec expiration après 30 jours d'inactivité
- Déconnexion manuelle disponible sur tous les écrans (menu profil)

### 2.2 Création de comptes

- **Seul l'Admin** crée tous les comptes (Partenaire, Closeuse, Livreur)
- **L'Admin assigne** chaque closeuse et chaque livreur à un partenaire
- **L'Admin peut réassigner** une closeuse ou un livreur à un autre partenaire à tout moment
- **Aucune inscription libre** — aucun utilisateur ne peut créer de compte lui-même
- **Le Partenaire** n'a aucun pouvoir de gestion sur les comptes de ses closeuses/livreurs

### 2.3 Politique de sécurité

- Mot de passe : **minimum 8 caractères**, 1 majuscule, 1 chiffre
- **Verrouillage** du compte après 5 tentatives échouées (déblocage uniquement par l'admin)
- Vérification OTP obligatoire lors de la **première connexion** et pour les **opérations de paiement**
- Toutes les communications chiffrées (HTTPS / TLS)
- Tokens JWT avec rafraîchissement automatique

### 2.4 Contrôle d'accès (RBAC)

| Action                                        | Admin | Partenaire | Closeuse | Livreur |
| --------------------------------------------- | :---: | :--------: | :------: | :-----: |
| Créer un utilisateur (tout rôle)              |  ✅   |     ❌     |    ❌    |   ❌    |
| Assigner closeuse/livreur à un partenaire     |  ✅   |     ❌     |    ❌    |   ❌    |
| Réassigner un utilisateur                     |  ✅   |     ❌     |    ❌    |   ❌    |
| Bloquer / débloquer un compte                 |  ✅   |     ❌     |    ❌    |   ❌    |
| Réinitialiser un mot de passe                 |  ✅   |     ❌     |    ❌    |   ❌    |
| Voir toutes les commandes (plateforme)        |  ✅   |     ❌     |    ❌    |   ❌    |
| Voir les commandes de son partenaire          |  ✅   |     ✅     |    ✅    |   ✅    |
| Créer une commande                            |  ❌   |     ❌     |    ✅    |   ❌    |
| Modifier une commande (avant prise)           |  ✅   |     ✅     |    ✅    |   ❌    |
| Annuler une commande                          |  ✅   |     ✅     |   ✅\*   |   ❌    |
| Prendre / livrer une commande                 |  ❌   |     ❌     |    ❌    |   ✅    |
| Voir ses closeuses / livreurs (lecture seule) |  ✅   |     ✅     |    ❌    |   ❌    |
| Voir les statistiques globales                |  ✅   |     ❌     |    ❌    |   ❌    |
| Voir les statistiques partenaire              |  ✅   |     ✅     |    ❌    |   ❌    |
| Configurer les zones                          |  ✅   |     ❌     |    ❌    |   ❌    |
| Gérer les finances / commissions              |  ✅   |     ❌     |    ❌    |   ❌    |

_\* Closeuse : annulation possible uniquement dans les 15 minutes suivant la création_

---

## 3. INTERFACES PAR RÔLE

### 3.1 Interface Closeuse

**Écran principal :**

- Bouton flottant **➕ Nouvelle commande**
- Liste de ses commandes du jour avec statut en couleur
- Barre de recherche par nom/téléphone client
- Filtres : statut, date, zone

**Formulaire de création de commande :**

| Champ                | Type                         | Obligatoire | Validation                            |
| -------------------- | ---------------------------- | :---------: | ------------------------------------- |
| Nom du client        | Texte                        |     ✅      | Min 2 caractères                      |
| Téléphone client     | Téléphone                    |     ✅      | Format valide (9 chiffres min)        |
| Téléphone secondaire | Téléphone                    |     ❌      | Format valide                         |
| Adresse de livraison | Texte + Autocomplete Maps    |     ✅      | —                                     |
| Point de repère      | Texte                        |     ❌      | —                                     |
| Zone                 | Sélection (liste prédéfinie) |     ✅      | Auto-détectée via adresse, modifiable |
| Produit(s)           | Texte                        |     ✅      | Min 2 caractères                      |
| Quantité             | Nombre                       |     ✅      | Min 1                                 |
| Prix total           | Nombre                       |     ✅      | > 0                                   |
| Frais de livraison   | Nombre                       |     ✅      | ≥ 0 (prérempli selon zone)            |
| Note / commentaire   | Texte                        |     ❌      | Max 500 caractères                    |

**Après validation :**

- Commande enregistrée avec statut **« En attente »**
- Notification push envoyée aux livreurs de la zone correspondante
- La closeuse peut **modifier** la commande tant qu'elle n'est pas prise
- La closeuse peut **annuler** dans les 15 minutes

**Actions disponibles sur une commande existante :**

- Voir le détail et l'historique
- Modifier (si statut = En attente)
- Annuler (dans le délai autorisé)
- Dupliquer (préremplir un nouveau formulaire)

---

### 3.2 Interface Livreur

**Écran principal :**

- **Onglet 1 — Disponibles** : commandes « En attente » dans sa zone (+ zones adjacentes configurées)
- **Onglet 2 — Mes commandes** : commandes qu'il a prises
- **Onglet 3 — Historique** : commandes terminées du jour / semaine

**Toggle de disponibilité :**

- Bouton ON/OFF en haut de l'écran
- Quand OFF : ne reçoit plus de notifications, ne peut pas prendre de commandes
- L'admin et le partenaire voient le statut de disponibilité de chaque livreur

**Actions sur une commande :**

| Action                | Effet                              | Condition                                |
| --------------------- | ---------------------------------- | ---------------------------------------- |
| **Prendre**           | Statut → « Prise en charge »       | Disponibilité ON, pas déjà max commandes |
| **En route**          | Statut → « En cours de livraison » | —                                        |
| **Livrée**            | Statut → « Livrée »                | Photo preuve obligatoire                 |
| **Tentative échouée** | Sous-statut à choisir (voir §4.1)  | Commentaire obligatoire                  |
| **Retour**            | Statut → « Retournée »             | Motif obligatoire                        |

**Règles métier du livreur :**

| Règle                     | Détail                                                                                                                                                                  |
| ------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Max commandes simultanées | **5** commandes en cours maximum                                                                                                                                        |
| Règle hors zone           | Si **2 commandes consécutives échouées hors zone** → le livreur est **bloqué hors zone pendant 24h** et reçoit une notification. L'admin et le partenaire sont alertés. |
| Délai de livraison        | Si une commande reste « En cours » plus de **3 heures** → notification automatique au partenaire et à l'admin                                                           |
| Conflit de prise          | Si 2 livreurs cliquent « Prendre » simultanément → **premier arrivé, premier servi** (transaction atomique Firebase)                                                    |
| Preuve de livraison       | Photo obligatoire via l'appareil photo (pas galerie) pour marquer « Livrée »                                                                                            |

---

### 3.3 Interface Partenaire

**Dashboard :**

- **Résumé du jour** : commandes créées, en cours, livrées, échouées
- **Graphique** : évolution sur 7 / 30 jours
- **Taux de livraison** affiché en pourcentage

**Sections :**

| Section        | Contenu                                                                                                                  |
| -------------- | ------------------------------------------------------------------------------------------------------------------------ |
| **Commandes**  | Liste complète avec filtres (statut, zone, closeuse, livreur, date). Recherche par nom/téléphone client.                 |
| **Closeuses**  | Liste de ses closeuses **(lecture seule)**, nombre de commandes créées, taux de confirmation                             |
| **Livreurs**   | Liste de ses livreurs **(lecture seule)**, statut (disponible/occupé/hors ligne), nombre de livraisons, taux de réussite |
| **Finances**   | Résumé financier : montants collectés, commissions, en attente de paiement                                               |
| **Paramètres** | Profil du partenaire uniquement (nom, email, téléphone). Aucune gestion d'utilisateurs.                                  |

> **Note :** Le partenaire ne peut ni créer, ni modifier, ni bloquer les comptes de ses closeuses ou livreurs. Toute la gestion des utilisateurs est centralisée chez l'admin.

---

### 3.4 Interface Admin

**Dashboard global :**

- Nombre total de commandes (aujourd'hui / semaine / mois)
- Répartition par statut (graphique circulaire)
- CA total de la plateforme
- Nombre d'utilisateurs actifs
- Alertes (comptes bloqués, anomalies, livraisons en retard)

**Sections :**

| Section                | Contenu                                                                                                                                                                                    |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Partenaires**        | CRUD complet, activation/désactivation, voir le dashboard d'un partenaire, voir ses closeuses et livreurs assignés                                                                         |
| **Utilisateurs**       | Créer / modifier / bloquer / supprimer tout utilisateur. **Assigner ou réassigner** une closeuse ou un livreur à un partenaire via un sélecteur de partenaire. Réinitialiser mot de passe. |
| **Commandes**          | Vue globale avec tous les filtres + export CSV/PDF                                                                                                                                         |
| **Statistiques**       | Tableaux de bord détaillés (voir §6)                                                                                                                                                       |
| **Zones**              | Gestion globale des zones (créer, modifier, dessiner polygones sur carte)                                                                                                                  |
| **Finances**           | Réconciliation globale, virements, commissions par partenaire                                                                                                                              |
| **Paramètres**         | Configuration plateforme (délais, limites, notifications, commissions)                                                                                                                     |
| **Journal d'activité** | Logs de toutes les actions critiques (qui, quoi, quand)                                                                                                                                    |

**Écran de gestion des utilisateurs (Admin) :**

- **Création** : formulaire avec champs nom, email, téléphone, rôle, mot de passe temporaire
- Pour les closeuses et livreurs : champ obligatoire **« Partenaire assigné »** (liste déroulante)
- Pour les livreurs : champ **« Zones assignées »** (sélection multiple)
- **Fiche utilisateur** : bouton **« Réassigner »** pour changer de partenaire
- **Historique des assignations** visible dans le journal d'activité

---

## 4. CYCLE DE VIE D'UNE COMMANDE

### 4.1 Diagramme d'états

```
                    ┌──────────────┐
                    │  EN ATTENTE  │ (Créée par la closeuse)
                    └──────┬───────┘
                           │ Livreur prend la commande
                    ┌──────▼───────┐
                    │ PRISE EN     │
                    │ CHARGE       │
                    └──────┬───────┘
                           │ Livreur part livrer
                    ┌──────▼───────┐
                    │  EN COURS    │
                    │  DE LIVRAISON│
                    └──────┬───────┘
                           │
              ┌────────────┼────────────┐
              │            │            │
       ┌──────▼──┐  ┌──────▼──┐  ┌─────▼──────┐
       │ LIVRÉE  │  │TENTATIVE│  │ RETOURNÉE  │
       │   ✅    │  │ ÉCHOUÉE │  │    🔴      │
       └─────────┘  └────┬────┘  └────────────┘
                         │
              ┌──────────┼──────────┐──────────┐
              │          │          │          │
         ┌────▼───┐ ┌───▼────┐ ┌──▼─────┐ ┌──▼──────┐
         │DÉCROCHE│ │INJOI-  │ │REPORTÉ │ │REFUS    │
         │  PAS   │ │GNABLE  │ │  ⏭️    │ │CLIENT   │
         └────────┘ └────────┘ └───┬────┘ └─────────┘
                                   │
                          (Reprogrammée → EN ATTENTE)
```

### 4.2 Règles de transition

| De → Vers                                | Qui                           | Conditions                               |
| ---------------------------------------- | ----------------------------- | ---------------------------------------- |
| En attente → Prise en charge             | Livreur                       | Disponibilité ON, < 5 commandes en cours |
| Prise en charge → En cours               | Livreur                       | —                                        |
| En cours → Livrée                        | Livreur                       | Photo preuve obligatoire                 |
| En cours → Tentative échouée             | Livreur                       | Sous-motif + commentaire obligatoire     |
| En cours → Retournée                     | Livreur                       | Motif obligatoire                        |
| Tentative échouée (Reporté) → En attente | Système                       | Automatique à la date reprogrammée       |
| En attente → Annulée                     | Closeuse / Partenaire / Admin | Closeuse : dans les 15 min uniquement    |
| Tout statut → Annulée                    | Admin                         | À tout moment                            |

### 4.3 Statuts de paiement (indépendant du statut de livraison)

| Statut paiement            | Description                            |
| -------------------------- | -------------------------------------- |
| **Non applicable**         | Commande pas encore livrée             |
| **En attente de paiement** | Livrée mais paiement non reçu          |
| **Payé (espèces)**         | Client a payé en cash au livreur       |
| **Payé (Wave)**            | Paiement reçu via Wave                 |
| **Remis au partenaire**    | Livreur a remis l'argent au partenaire |

---

## 5. MODÈLE DE DONNÉES

### 5.1 Collections Firebase (Firestore)

**`users`**

```json
{
  "id": "string (auto)",
  "email": "string",
  "phone": "string",
  "displayName": "string",
  "role": "admin | partenaire | closeuse | livreur",
  "partenaireId": "string | null",
  "isActive": "bool",
  "isAvailable": "bool",
  "zones": ["string"],
  "fcmToken": "string",
  "assignedAt": "timestamp",
  "assignedBy": "string",
  "createdAt": "timestamp",
  "createdBy": "string",
  "lastLogin": "timestamp",
  "failedLoginAttempts": "number",
  "isLocked": "bool"
}
```

| Champ          | Description                                                                                     |
| -------------- | ----------------------------------------------------------------------------------------------- |
| `partenaireId` | ID du partenaire auquel l'utilisateur est assigné. `null` pour les admins. Assigné par l'admin. |
| `isAvailable`  | Pertinent uniquement pour les livreurs (toggle de disponibilité).                               |
| `zones`        | Zones assignées, pertinent pour les livreurs.                                                   |
| `assignedAt`   | Date à laquelle l'admin a assigné/réassigné l'utilisateur au partenaire actuel.                 |
| `assignedBy`   | ID de l'admin qui a effectué la dernière assignation.                                           |
| `createdBy`    | ID de l'admin qui a créé le compte.                                                             |

**`partenaires`**

```json
{
  "id": "string (auto)",
  "name": "string",
  "phone": "string",
  "email": "string",
  "address": "string",
  "logoUrl": "string | null",
  "commissionRate": "number",
  "isActive": "bool",
  "createdAt": "timestamp",
  "createdBy": "string"
}
```

| Champ            | Description                                                              |
| ---------------- | ------------------------------------------------------------------------ |
| `commissionRate` | Pourcentage de commission prélevé par la plateforme sur chaque commande. |
| `createdBy`      | ID de l'admin qui a créé le partenaire.                                  |

**`commandes`**

```json
{
  "id": "string (auto)",
  "partenaireId": "string",
  "closeuseId": "string",
  "livreurId": "string | null",

  "client": {
    "name": "string",
    "phone": "string",
    "phoneSecondary": "string | null",
    "address": "string",
    "landmark": "string | null",
    "location": "GeoPoint | null"
  },

  "product": "string",
  "quantity": "number",
  "price": "number",
  "deliveryFee": "number",
  "totalAmount": "number",

  "zoneId": "string",

  "status": "en_attente | prise_en_charge | en_cours | livree | tentative_echouee | retournee | annulee",

  "failureReason": "decroche_pas | injoignable | reporte | refus_client | null",
  "failureComment": "string | null",
  "scheduledRetryDate": "timestamp | null",

  "paymentStatus": "non_applicable | en_attente | paye_especes | paye_wave | remis",

  "proofPhotoUrl": "string | null",
  "note": "string | null",

  "createdAt": "timestamp",
  "takenAt": "timestamp | null",
  "deliveredAt": "timestamp | null",
  "cancelledAt": "timestamp | null",
  "updatedAt": "timestamp"
}
```

| Champ                | Description                                                                 |
| -------------------- | --------------------------------------------------------------------------- |
| `partenaireId`       | Hérité de la closeuse qui crée la commande. Sert à l'isolation des données. |
| `totalAmount`        | `price + deliveryFee`, calculé automatiquement.                             |
| `scheduledRetryDate` | Date de reprogrammation si le motif d'échec est « Reporté ».                |
| `proofPhotoUrl`      | URL Firebase Storage de la photo preuve de livraison.                       |

**`zones`**

```json
{
  "id": "string (auto)",
  "name": "string",
  "polygon": ["GeoPoint"],
  "defaultDeliveryFee": "number",
  "isActive": "bool",
  "createdAt": "timestamp",
  "createdBy": "string"
}
```

**`activity_log`**

```json
{
  "id": "string (auto)",
  "userId": "string",
  "action": "string",
  "targetType": "commande | user | partenaire | zone",
  "targetId": "string",
  "details": "map",
  "timestamp": "timestamp"
}
```

| Exemples d'actions loguées                                     |
| -------------------------------------------------------------- |
| `user_created` — Création d'un utilisateur                     |
| `user_assigned` — Assignation d'un utilisateur à un partenaire |
| `user_reassigned` — Réassignation à un autre partenaire        |
| `user_blocked` — Blocage d'un compte                           |
| `commande_creee` — Création d'une commande                     |
| `statut_modifie` — Changement de statut d'une commande         |
| `paiement_modifie` — Changement de statut de paiement          |

**`notifications`**

```json
{
  "id": "string (auto)",
  "userId": "string",
  "title": "string",
  "body": "string",
  "type": "nouvelle_commande | commande_prise | commande_livree | alerte | blocage",
  "isRead": "bool",
  "data": "map",
  "createdAt": "timestamp"
}
```

### 5.2 Isolation des données

- **Règles de sécurité Firestore** : chaque requête filtre par `partenaireId`
- Un partenaire ne voit **jamais** les données d'un autre partenaire
- Les closeuses et livreurs ne voient que les commandes de leur `partenaireId`
- L'admin a un accès transversal à toutes les données
- Les règles sont appliquées côté **serveur** (Firestore Security Rules) — jamais uniquement côté client

---

## 6. STATISTIQUES & RAPPORTS

### 6.1 Statistiques Partenaire

| Métrique                                                            | Période               |
| ------------------------------------------------------------------- | --------------------- |
| Commandes créées                                                    | Jour / Semaine / Mois |
| Commandes livrées                                                   | Jour / Semaine / Mois |
| Taux de livraison (%)                                               | Jour / Semaine / Mois |
| Taux d'échec par motif                                              | Semaine / Mois        |
| CA total / Montant collecté                                         | Jour / Semaine / Mois |
| Performance par closeuse (nb commandes, taux confirmation)          | Semaine / Mois        |
| Performance par livreur (nb livraisons, taux réussite, délai moyen) | Semaine / Mois        |
| Commandes par zone                                                  | Semaine / Mois        |

### 6.2 Statistiques Admin (en plus de tout ce qui précède, agrégé)

| Métrique                                         | Période               |
| ------------------------------------------------ | --------------------- |
| CA plateforme (commissions totales)              | Jour / Semaine / Mois |
| Nombre d'utilisateurs actifs par rôle            | Jour                  |
| Partenaires les plus actifs (classement)         | Mois                  |
| Zones les plus demandées                         | Mois                  |
| Temps moyen de livraison                         | Semaine               |
| Taux de livraison global                         | Semaine / Mois        |
| Livreurs les plus performants (cross-partenaire) | Mois                  |

### 6.3 Export

- **CSV** et **PDF** pour toutes les listes de commandes
- Filtre par date, statut, zone, closeuse, livreur
- Disponible pour le partenaire (ses données) et l'admin (toutes les données)

---

## 7. NOTIFICATIONS

### 7.1 Push Notifications (FCM)

| Événement                     | Destinataire                      | Message                                         |
| ----------------------------- | --------------------------------- | ----------------------------------------------- |
| Nouvelle commande créée       | Livreurs de la zone (disponibles) | « Nouvelle commande à [Zone] — [Produit] »      |
| Commande prise                | Closeuse concernée                | « Votre commande #X a été prise par [Livreur] » |
| Commande livrée               | Closeuse + Partenaire             | « Commande #X livrée avec succès »              |
| Tentative échouée             | Closeuse + Partenaire             | « Commande #X : [motif] — [commentaire] »       |
| Livraison en retard (> 3h)    | Partenaire + Admin                | « Commande #X en cours depuis plus de 3h »      |
| Livreur bloqué (hors zone)    | Livreur + Partenaire + Admin      | « Blocage hors zone activé pour 24h »           |
| Compte bloqué                 | Utilisateur concerné              | « Votre compte a été temporairement bloqué »    |
| Utilisateur assigné/réassigné | Utilisateur + Partenaire          | « [Nom] a été assigné(e) à votre équipe »       |

### 7.2 Notifications in-app

- Centre de notifications accessible depuis toutes les interfaces (icône cloche)
- Badge compteur de non-lues
- Marquage lu / tout marquer lu

---

## 8. GESTION DES ZONES & GOOGLE MAPS

### 8.1 Définition des zones

- **Seul l'admin** peut créer, modifier et supprimer les zones
- Chaque zone est un **polygone** dessiné sur une carte Google Maps
- Chaque zone a un nom + frais de livraison par défaut
- Un livreur peut être assigné à **une ou plusieurs zones** par l'admin

### 8.2 Utilisation de Google Maps

| Fonctionnalité           | Détail                                                                          |
| ------------------------ | ------------------------------------------------------------------------------- |
| **Autocomplete adresse** | Dans le formulaire de commande (Places API)                                     |
| **Détection de zone**    | Quand une adresse est saisie, la zone est auto-détectée (point-in-polygon)      |
| **Carte de suivi**       | Le partenaire et l'admin voient les commandes en cours sur une carte            |
| **Itinéraire livreur**   | Le livreur peut lancer la navigation vers l'adresse (intent Google Maps / Waze) |

### 8.3 Géolocalisation livreur

- Position du livreur mise à jour **toutes les 60 secondes** quand il est en livraison
- Visible par le partenaire et l'admin sur la carte
- Arrêt du tracking quand disponibilité = OFF

---

## 9. PAIEMENTS & FINANCES

### 9.1 Flux financier

```
Client ──(paye)──▶ Livreur ──(remet)──▶ Partenaire ──(commission)──▶ Admin/Plateforme
```

### 9.2 Modes de paiement acceptés

- **Espèces** : le livreur collecte et remet au partenaire
- **Wave** : le client paie via Wave (intégration API Wave)

### 9.3 Intégration Wave

- Génération d'un **lien de paiement** ou **QR code** pour chaque commande
- Webhook de confirmation : quand le paiement est reçu, le statut paiement passe automatiquement à « Payé (Wave) »
- Rapprochement automatique montant attendu vs reçu

### 9.4 Réconciliation

- Le livreur déclare la remise des fonds (bouton « Fonds remis »)
- Le partenaire confirme la réception
- L'admin voit le solde de chaque partenaire et les commissions dues
- La commission plateforme est calculée automatiquement : `totalAmount × commissionRate`

---

## 10. STACK TECHNIQUE

| Composant          | Technologie                                                   | Justification                                            |
| ------------------ | ------------------------------------------------------------- | -------------------------------------------------------- |
| Framework mobile   | **Flutter 3.x**                                               | Cross-platform (Android + iOS), une seule codebase       |
| Backend / BDD      | **Firebase** (Auth, Firestore, Cloud Functions, FCM, Storage) | Temps réel natif, serverless, scaling auto               |
| Stockage médias    | **Firebase Storage**                                          | Intégré nativement, photos preuve de livraison           |
| Cartes             | **Google Maps SDK + Places API**                              | Autocomplete, géocodage, polygones, navigation           |
| Paiement           | **API Wave**                                                  | Paiement mobile dominant dans la zone                    |
| Notifications push | **Firebase Cloud Messaging (FCM)**                            | Intégré à Firebase                                       |
| Logique serveur    | **Cloud Functions (Node.js)**                                 | Webhooks Wave, transactions atomiques, tâches planifiées |
| CI/CD              | **GitHub Actions + Fastlane**                                 | Build et déploiement automatisés                         |
| Analytics          | **Firebase Analytics**                                        | Suivi d'usage gratuit                                    |
| Crashlytics        | **Firebase Crashlytics**                                      | Rapports de crash en temps réel                          |

### 10.1 Architecture

```
┌──────────────┐     ┌───────────────────┐
│  App Flutter  │◄───▶│  Firebase Auth     │
│  (Mobile)     │     ├───────────────────┤
│               │◄───▶│  Cloud Firestore   │ (temps réel)
│               │     ├───────────────────┤
│               │◄───▶│  Firebase Storage   │ (photos preuves)
│               │     ├───────────────────┤
│               │◄────│  FCM               │ (push notifications)
└──────────────┘     └───────────────────┘
                              ▲
                              │
                     ┌────────▼────────┐
                     │ Cloud Functions  │
                     │ - Webhooks Wave  │
                     │ - Tâches cron    │
                     │ - Transactions   │
                     │ - Notifications  │
                     │ - Assignations   │
                     └────────┬────────┘
                              │
                      ┌───────▼───────┐
                      │   API Wave    │
                      └───────────────┘
```

---

## 11. DESIGN & UX

### 11.1 Principes

- **Mobile-first** : optimisé pour utilisation d'une main
- **Boutons larges** (min 48dp de hauteur) : utilisable par les livreurs en mouvement
- **Feedback immédiat** : loader, toast, animations de confirmation
- **Mode sombre** : optionnel, toggle dans les paramètres

### 11.2 Code couleur des statuts de commande

| Couleur       | Statut                |
| ------------- | --------------------- |
| ⚪ Gris clair | En attente            |
| 🔵 Bleu       | Prise en charge       |
| 🟠 Orange     | En cours de livraison |
| 🟢 Vert       | Livrée                |
| 🔴 Rouge      | Tentative échouée     |
| ⬛ Noir       | Retournée             |
| 🟡 Jaune      | Reporté               |
| ⛔ Gris foncé | Annulée               |

### 11.3 Code couleur des paiements

| Couleur   | Statut                 |
| --------- | ---------------------- |
| ⚪ Gris   | Non applicable         |
| 🟠 Orange | En attente de paiement |
| 🟢 Vert   | Payé                   |
| 🔵 Bleu   | Remis au partenaire    |

### 11.4 Typographie & composants

- Police : **Inter** ou **Poppins** (lisibilité mobile)
- Taille minimum : 14sp pour le corps de texte
- Composants Material Design 3
- Couleur primaire de la marque à définir avec le client

---

## 12. GESTION HORS-LIGNE

| Fonctionnalité             | Comportement hors-ligne                                |
| -------------------------- | ------------------------------------------------------ |
| Consulter ses commandes    | ✅ Cache local (dernière synchro)                      |
| Créer une commande         | ✅ Mise en file d'attente, envoi auto à la reconnexion |
| Changer un statut          | ✅ Mis en file d'attente, synchro auto                 |
| Photo preuve               | ✅ Stockée localement, upload à la reconnexion         |
| Recevoir des notifications | ❌ Reçues à la reconnexion                             |
| Voir la carte              | ❌ Nécessite connexion                                 |

- Indicateur visuel clair quand l'app est hors-ligne (bandeau rouge « Hors connexion »)
- Résolution de conflits : **dernière écriture gagne** (avec timestamp serveur)

---

## 13. SÉCURITÉ

| Mesure              | Détail                                                            |
| ------------------- | ----------------------------------------------------------------- |
| Authentification    | Firebase Auth (email/phone + password)                            |
| Autorisation        | Firestore Security Rules + vérification rôle côté Cloud Functions |
| Chiffrement         | TLS en transit, chiffrement au repos (Firebase standard)          |
| Isolation données   | Filtrage obligatoire par `partenaireId` dans toutes les requêtes  |
| Gestion centralisée | Seul l'admin crée et assigne les utilisateurs                     |
| Logs d'audit        | Toute action critique enregistrée dans `activity_log`             |
| Protection API      | Rate limiting sur les Cloud Functions sensibles                   |
| Validation          | Validation côté client ET côté serveur (Cloud Functions)          |
| Sauvegarde          | Exports Firestore automatiques quotidiens                         |
| Obfuscation         | Code Flutter obfusqué pour les builds de production               |

---

## 14. PERFORMANCE & SCALABILITÉ

| Aspect                      | Cible                                                |
| --------------------------- | ---------------------------------------------------- |
| Temps de chargement initial | < 3 secondes                                         |
| Mise à jour temps réel      | < 1 seconde (Firestore listeners)                    |
| Pagination des listes       | 20 éléments par page, chargement infini              |
| Taille de l'APK             | < 30 MB                                              |
| Utilisateurs simultanés     | Jusqu'à 1 000 (scaling Firebase auto)                |
| Requêtes Firestore          | Index composites pour toutes les requêtes fréquentes |

---

## 15. TESTS

| Type                    | Couverture                                                                 |
| ----------------------- | -------------------------------------------------------------------------- |
| **Tests unitaires**     | Logique métier (règles de zone, transitions de statut, calculs financiers) |
| **Tests widgets**       | Composants critiques (formulaire commande, liste commandes)                |
| **Tests d'intégration** | Flux complets (création → prise → livraison)                               |
| **Tests de sécurité**   | Firestore Rules : vérifier l'isolation des données                         |
| **Tests manuels**       | Parcours utilisateur par rôle avant chaque release                         |

---

## 16. DÉPLOIEMENT & MAINTENANCE

### 16.1 Environnements

| Environnement  | Firebase Project          | Usage                   |
| -------------- | ------------------------- | ----------------------- |
| **Dev**        | express-logistics-dev     | Développement quotidien |
| **Staging**    | express-logistics-staging | Tests pré-production    |
| **Production** | express-logistics-prod    | Application live        |

### 16.2 Mise à jour forcée

- Vérification de la version minimum au lancement de l'app
- Si version trop ancienne → écran « Mise à jour requise » avec lien vers le store
- Configurable à distance via **Firebase Remote Config**

### 16.3 Monitoring

- **Firebase Crashlytics** : rapports de crash en temps réel
- **Firebase Performance** : monitoring des temps de réponse
- Alertes automatiques si taux de crash > 1%

---

## 17. LIVRABLES ATTENDUS

| #   | Livrable                | Format                                    |
| --- | ----------------------- | ----------------------------------------- |
| 1   | Code source complet     | Repository Git (GitHub/GitLab)            |
| 2   | APK signé (Android)     | .aab / .apk                               |
| 3   | Build iOS               | .ipa (via TestFlight)                     |
| 4   | Documentation technique | README + architecture doc                 |
| 5   | Guide d'utilisation     | PDF par rôle                              |
| 6   | Configuration Firebase  | Firestore rules, indexes, Cloud Functions |
| 7   | Comptes de test         | 1 par rôle pour la recette                |

---

## 18. PHASES DE DÉVELOPPEMENT

| Phase                            | Contenu                                                                                   |
| -------------------------------- | ----------------------------------------------------------------------------------------- |
| **Phase 1 — Fondations**         | Auth + RBAC + Gestion des utilisateurs par l'admin + Assignation aux partenaires          |
| **Phase 2 — Commandes**          | Interface Closeuse (création commande) + Interface Livreur (prise/livraison) + Temps réel |
| **Phase 3 — Zones & Carte**      | Gestion des zones + Google Maps (autocomplete, détection zone, carte de suivi)            |
| **Phase 4 — Partenaire & Stats** | Interface Partenaire (lecture seule) + Statistiques + Export CSV/PDF                      |
| **Phase 5 — Paiements**          | Intégration Wave + Flux financier + Réconciliation                                        |
| **Phase 6 — Admin complet**      | Dashboard admin + Journal d'activité + Monitoring + Notifications complètes               |
| **Phase 7 — Finalisation**       | Mode hors-ligne + Tests + Optimisation + Déploiement stores                               |

---

## ANNEXE A — GLOSSAIRE

| Terme                   | Définition                                                                                                      |
| ----------------------- | --------------------------------------------------------------------------------------------------------------- |
| **Closeuse**            | Opératrice qui contacte le client par téléphone pour confirmer la commande et la crée dans le système.          |
| **Partenaire**          | Entreprise (boutique, e-commerce) qui confie ses livraisons à la plateforme.                                    |
| **Zone**                | Zone géographique définie par un polygone sur la carte, utilisée pour la répartition des livraisons.            |
| **Preuve de livraison** | Photographie prise par le livreur au moment de la remise du colis au client.                                    |
| **Réconciliation**      | Processus de vérification que les montants collectés par les livreurs correspondent aux montants des commandes. |
| **Commission**          | Pourcentage prélevé par la plateforme sur chaque commande livrée.                                               |

---

_Fin du cahier de charge — Express Logistics Pro v1.0_
