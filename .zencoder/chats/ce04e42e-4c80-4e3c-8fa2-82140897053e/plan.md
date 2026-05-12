# Plan d'implementation

## Complexite

Niveau: hard

Le travail touche le modele de donnees utilisateur, les services metier commande/notifications, la Cloud Function FCM et plusieurs ecrans Flutter.

## Contexte technique

- Frontend: Flutter / Dart avec Provider, Firestore, Firebase Auth, Firebase Messaging
- Backend applicatif: logique metier majoritairement dans `lib/services/*.dart`
- Push: document `notifications/{id}` en Firestore puis envoi FCM via `functions/index.js`
- Images produit: abstraction deja presente dans `lib/widgets/product_image.dart` et `lib/widgets/common_widgets.dart`

## Approche recommandee

### 1. Photos produit

- Conserver `ProductImage` comme brique unique de rendu.
- Reutiliser `ProductPhoto` / `ProductThumbnail` pour les cas ou il faut fallback sur le catalogue via `productId`.
- Remplacer les usages directs restants de `CachedNetworkImage` pour les photos produit par ces widgets unifies.
- Verifier les flux de creation et edition de commande pour s'assurer que `produitPhotoUrl` est renseigne depuis `ProduitCatalogue.photoUrl`.

### 2. Limite de 2 commandes actives par livreur

- Aligner la regle metier sur 2 slots via `AppConstants.maxSimultaneousCommands`.
- Centraliser la definition "commande active" dans `CommandeService` avec:
  - `priseEnCharge`
  - `enCours`
  - `tentativeEchouee`
- Faire respecter la limite dans la transaction `takeCommande()` avant reservation du stock.
- Exposer un stream/compteur reutilisable pour la UI livreur.
- Desactiver `Prendre` cote UI et afficher:
  - une banniere d'information sur l'onglet commandes disponibles
  - un compteur visible `x/2` dans le dashboard livreur

### 3. Notifications cloisonnees par utilisateur connecte

- Migrer du champ unique `fcmToken` vers une collection/listing par utilisateur sous `users/{uid}/fcmTokens` n'est pas directement compatible avec l'architecture actuelle, car les utilisateurs sont stockes dans plusieurs collections de role.
- Approche compatible recommande:
  - garder la source de verite dans chaque document role utilisateur
  - remplacer `fcmToken` par `fcmTokens: []` sur les profils role
  - a la connexion:
    - ajouter le token au user connecte
    - supprimer ce token de toutes les autres collections role/documents
  - au refresh du token:
    - refaire l'upsert + nettoyage croise
  - a la deconnexion:
    - retirer le token du document de l'utilisateur courant avant `signOut()`
  - a la reception:
    - inclure `targetUserId` dans les payloads push
    - ignorer cote client toute notif dont `targetUserId != currentUser.id`
  - cote Cloud Function:
    - envoyer vers tous les tokens du destinataire et retirer seulement le token invalide concerne

## Fichiers critiques a modifier

### Images produit

- `lib/widgets/product_image.dart`
- `lib/widgets/common_widgets.dart`
- `lib/screens/shared/commande_detail_screen.dart`
- `lib/screens/livreur/livreur_dashboard.dart`
- `lib/screens/gestionnaire_stock/gestionnaire_stock_dashboard.dart`
- `lib/screens/shared/finances_screen.dart`
- verifier aussi les ecrans deja bases sur `CommandeCard`: `admin_dashboard.dart`, `closeuse_dashboard.dart`, `partenaire_dashboard.dart`, `secretaire_dashboard.dart`

### Limite commandes livreur

- `lib/config/app_constants.dart`
- `lib/models/enums.dart` si on ajoute un helper d'extension statut actif
- `lib/services/commande_service.dart`
- `lib/screens/livreur/livreur_dashboard.dart`

### Notifications FCM

- `lib/models/user.dart`
- `lib/services/user_service.dart`
- `lib/services/auth_service.dart` si besoin d'exposer le token courant / ordre logout
- `lib/providers/app_state.dart`
- `lib/services/notification_service.dart`
- `lib/main.dart`
- `functions/index.js`

## Changements detailles

### Lot 1. Homogeneisation photos produit

- Auditer chaque rendu de photo produit:
  - detail commande
  - cartes livreur
  - stock livreur
  - dashboards listing commandes
  - vues finances liees a des commandes
- Laisser les preuves photo et justificatifs financiers sur `CachedNetworkImage` si ce ne sont pas des photos produit.
- Garder le fallback catalogue par `productId` quand `produitPhotoUrl` est vide.
- Verifier creation/edition:
  - `closeuse_dashboard.dart`
  - `secretaire_dashboard.dart`
  - `edit_commande_screen.dart`

### Lot 2. Regle 2 commandes max

- Modifier `AppConstants.maxSimultaneousCommands` de 5 a 2.
- Ajouter dans `CommandeService` une source unique des statuts actifs:
  - soit `static const activeLivreurStatuses`
  - soit extension `CommandeStatus.isLivreurActive`
- Mettre a jour:
  - `getLivreurActiveCount()` pour compter aussi `tentativeEchouee`
  - `takeCommande()` pour verifier ce compteur dans la transaction avant toute prise
- Cote UI livreur:
  - calculer/afficher `activeCount/2`
  - afficher une banniere quand `activeCount >= 2`
  - desactiver le CTA `Prendre` et adapter le message d'erreur si la transaction refuse quand meme
- Verifier les onglets:
  - "Mes commandes" doit probablement inclure aussi `tentativeEchouee` si vous la considerez encore "sur ses bras"
  - "Historique" ne doit plus afficher `tentativeEchouee` si elle compte comme active

### Lot 3. Cloisonnement notifications

- Etendre le modele utilisateur:
  - remplacer/retrocompatibiliser `fcmToken` par `List<String> fcmTokens`
- Ajouter dans `UserService`:
  - `registerFcmTokenForUser(userId, role, token)` avec nettoyage global sur toutes les collections role
  - `removeFcmTokenForUser(userId, role, token)`
  - `removeFcmTokenFromAllUsers(token, {exceptUserId, exceptRole})`
- Dans `AppState`:
  - memoriser le dernier token init FCM
  - a l'initialisation login: enregistrer + nettoyer
  - au refresh: re-enregistrer + nettoyer
  - au logout: retirer le token avant `AuthService.signOut()`
  - filtrer les callbacks `onForegroundMessage`, `onMessageOpenedApp`, `onLocalNotificationTap`
- Dans `NotificationService`:
  - inclure `targetUserId` dans chaque document cree pour les envois mono/multi-utilisateur
  - verifier le destinataire avant affichage local / navigation
- Dans `functions/index.js`:
  - lire `fcmTokens` au lieu de `fcmToken`
  - envoyer un message par token
  - retirer uniquement les tokens invalides

## Audit role -> notifications a confirmer pendant implementation

- `commande_creee`: aujourd'hui notifie partenaire + livreurs disponibles en zone
- `commande_prise_en_charge`: partenaire + closeuse
- `commande_en_cours`: partenaire + closeuse
- `commande_livree`: partenaire + closeuse
- `commande_echouee`: partenaire + closeuse + livreur assigne
- `commande_retournee`: aujourd'hui partenaire + closeuse uniquement
- `fonds_remis_plateforme`: admins + partenaire
- `fonds_confirmes_plateforme`: partenaire + closeuse + livreur
- `retour_entrepot_confirme`: partenaire + closeuse + livreur
- `reversement_partenaire_effectue`: partenaire + closeuse + livreur

Points d'audit pendant execution:
- verifier si les gestionnaires stock doivent etre ajoutes sur certains retours
- verifier si les livreurs "disponibles" doivent etre filtres par zone ET partenaire lors des notifications `commande_disponible`
- verifier que les closeuses ne recoivent que les commandes qu'elles ont creees, ce qui semble deja vrai via `commande.closeuseId`

## Risques et points d'attention

- Le schema "users/{uid}/fcmTokens" propose n'est pas directement applicable sans introduire une collection transverse d'identites; cela serait un refactor plus large. La solution `fcmTokens` sur chaque collection role respecte l'architecture existante et resout la fuite d'appareil partage.
- La verification du nombre de commandes actives dans une transaction Firestore devra utiliser une requete transactionnelle compatible; sinon il faudra faire un controle transactionnel sur documents commandes du livreur ou un compteur derive.
- Le reclassement de `tentativeEchouee` entre "en cours" et "historique" change l'UX livreur et devra etre assume partout de facon coherente.

## Verification

- Executer l'analyse Flutter sur les fichiers touches.
- Verifier les diagnostics VS Code des fichiers modifies.
- Tester manuellement:
  - creation commande closeuse/secretaire avec et sans photo produit
  - edition commande et persistance de `produitPhotoUrl`
  - dashboard livreur avec 0/2, 1/2, 2/2
  - refus backend `takeCommande()` quand 2 commandes actives existent deja
  - statut `tentativeEchouee` comptabilise bien comme actif
  - connexion/logout successifs de plusieurs comptes sur le meme appareil et nettoyage des tokens
  - notification recue par un mauvais compte => ignoree silencieusement
  - envoi push multi-token via Cloud Function avec nettoyage des tokens invalides
