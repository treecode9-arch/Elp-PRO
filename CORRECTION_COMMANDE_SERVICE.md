# Guide de Correction des Appels CommandeService

## Méthodes Modifiées

Les méthodes suivantes nécessitent maintenant le paramètre `commande` :

1. `markAsDelivered` - ajouter `commande: c` ou `commande: commande`
2. `markTentativeEchouee` - ajouter `commande: c` ou `commande: commande`
3. `markAsRefused` - ajouter `commande: c` ou `commande: commande`
4. `markAsReturned` - ajouter `commande: c` ou `commande: commande`

## Fichiers à Corriger

### lib/screens/livreur/livreur_dashboard.dart

**Ligne 1209** - markTentativeEchouee dans _showReleaseDialog
```dart
// AVANT
await _commandeService.markTentativeEchouee(
  commandeId: c.id,
  userId: userId,
  failureReason: selectedReason!,
  failureComment: commentCtrl.text.isNotEmpty ? commentCtrl.text : null,
);

// APRÈS
await _commandeService.markTentativeEchouee(
  commandeId: c.id,
  userId: userId,
  failureReason: selectedReason!,
  commande: c,  // ✅ AJOUTER
  failureComment: commentCtrl.text.isNotEmpty ? commentCtrl.text : null,
);
```

**Ligne 1287** - markAsDelivered dans _markDeliveredFromCard
```dart
// AVANT
await _commandeService.markAsDelivered(
  commandeId: commande.id,
  userId: userId,
  paymentStatus: paymentStatus,
);

// APRÈS
await _commandeService.markAsDelivered(
  commandeId: commande.id,
  userId: userId,
  paymentStatus: paymentStatus,
  commande: commande,  // ✅ AJOUTER
);
```

**Ligne 1435** - markAsRefused dans _showFailureDialogFromCard
```dart
// AVANT
await _commandeService.markAsRefused(
  commandeId: commande.id,
  userId: userId,
  failureReason: selectedReason!,
  failureComment: commentCtrl.text.trim(),
);

// APRÈS
await _commandeService.markAsRefused(
  commandeId: commande.id,
  userId: userId,
  failureReason: selectedReason!,
  commande: commande,  // ✅ AJOUTER
  failureComment: commentCtrl.text.trim(),
);
```

**Ligne 1442** - markTentativeEchouee dans _showFailureDialogFromCard
```dart
// AVANT
await _commandeService.markTentativeEchouee(
  commandeId: commande.id,
  userId: userId,
  failureReason: selectedReason!,
  failureComment: commentCtrl.text.trim(),
  scheduledRetryDate: scheduledRetryDate,
);

// APRÈS
await _commandeService.markTentativeEchouee(
  commandeId: commande.id,
  userId: userId,
  failureReason: selectedReason!,
  commande: commande,  // ✅ AJOUTER
  failureComment: commentCtrl.text.trim(),
  scheduledRetryDate: scheduledRetryDate,
);
```

**Ligne 1599** - markAsReturned dans _reportReturnIssue
```dart
// AVANT
await _commandeService.markAsReturned(
  commandeId: commande.id,
  userId: userId,
  failureReason: reason,
  failureComment: comment,
  failureQuantity: failureQuantity,
  proofPhotoUrl: proofPhotoUrl,
);

// APRÈS
await _commandeService.markAsReturned(
  commandeId: commande.id,
  userId: userId,
  commande: commande,  // ✅ AJOUTER
  failureReason: reason,
  failureComment: comment,
  failureQuantity: failureQuantity,
  proofPhotoUrl: proofPhotoUrl,
);
```

### lib/screens/shared/commande_detail_screen.dart

**Ligne 1072** - markTentativeEchouee
**Ligne 1549** - markAsDelivered
**Ligne 1980** - markAsRefused
**Ligne 1987** - markTentativeEchouee
**Ligne 2141** - markAsReturned

Même pattern : ajouter `commande: widget.commande` ou `commande: commande` selon le contexte.

## Commande de Recherche

Pour trouver tous les appels à corriger :
```bash
findstr /S /N "markTentativeEchouee\|markAsDelivered\|markAsRefused\|markAsReturned" lib\screens\*.dart
```

## Vérification

Après correction, compiler avec :
```bash
flutter run
```

Tous les erreurs "Required named parameter 'commande' must be provided" doivent disparaître.
