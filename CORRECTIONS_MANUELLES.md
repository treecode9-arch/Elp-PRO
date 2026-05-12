# CORRECTIONS RAPIDES - Ajouter le paramètre `commande`

## lib/screens/livreur/livreur_dashboard.dart

### Ligne ~1209 - Dans _showReleaseDialog
CHERCHER:
```dart
await _commandeService.markTentativeEchouee(
  commandeId: c.id,
  userId: userId,
  failureReason: selectedReason!,
  failureComment: commentCtrl.text.isNotEmpty ? commentCtrl.text : null,
);
```

REMPLACER PAR:
```dart
await _commandeService.markTentativeEchouee(
  commandeId: c.id,
  userId: userId,
  failureReason: selectedReason!,
  commande: c,
  failureComment: commentCtrl.text.isNotEmpty ? commentCtrl.text : null,
);
```

### Ligne ~1287 - Dans _markDeliveredFromCard
CHERCHER:
```dart
await _commandeService.markAsDelivered(
  commandeId: commande.id,
  userId: userId,
  paymentStatus: paymentStatus,
);
```

REMPLACER PAR:
```dart
await _commandeService.markAsDelivered(
  commandeId: commande.id,
  userId: userId,
  paymentStatus: paymentStatus,
  commande: commande,
);
```

### Ligne ~1435 - Dans _showFailureDialogFromCard (markAsRefused)
CHERCHER:
```dart
await _commandeService.markAsRefused(
  commandeId: commande.id,
  userId: userId,
  failureReason: selectedReason!,
  failureComment: commentCtrl.text.trim(),
);
```

REMPLACER PAR:
```dart
await _commandeService.markAsRefused(
  commandeId: commande.id,
  userId: userId,
  failureReason: selectedReason!,
  commande: commande,
  failureComment: commentCtrl.text.trim(),
);
```

### Ligne ~1442 - Dans _showFailureDialogFromCard (markTentativeEchouee)
CHERCHER:
```dart
await _commandeService.markTentativeEchouee(
  commandeId: commande.id,
  userId: userId,
  failureReason: selectedReason!,
  failureComment: commentCtrl.text.trim(),
  scheduledRetryDate: scheduledRetryDate,
);
```

REMPLACER PAR:
```dart
await _commandeService.markTentativeEchouee(
  commandeId: commande.id,
  userId: userId,
  failureReason: selectedReason!,
  commande: commande,
  failureComment: commentCtrl.text.trim(),
  scheduledRetryDate: scheduledRetryDate,
);
```

### Ligne ~1599 - Dans _reportReturnIssue
CHERCHER:
```dart
await _commandeService.markAsReturned(
  commandeId: commande.id,
  userId: userId,
  failureReason: reason,
  failureComment: comment,
  failureQuantity: failureQuantity,
  proofPhotoUrl: proofPhotoUrl,
);
```

REMPLACER PAR:
```dart
await _commandeService.markAsReturned(
  commandeId: commande.id,
  userId: userId,
  commande: commande,
  failureReason: reason,
  failureComment: comment,
  failureQuantity: failureQuantity,
  proofPhotoUrl: proofPhotoUrl,
);
```

## lib/screens/shared/commande_detail_screen.dart

Même pattern - ajouter `commande: widget.commande,` ou `commande: commande,` après `userId:` dans tous les appels à:
- markTentativeEchouee (2 occurrences)
- markAsDelivered (1 occurrence)
- markAsRefused (1 occurrence)
- markAsReturned (1 occurrence)

## ASTUCE
Dans VS Code / votre IDE:
1. Ctrl+F pour chercher
2. Chercher "markAsDelivered(" ou "markTentativeEchouee(" etc.
3. Ajouter la ligne `commande: ` après `userId:`
4. Sauvegarder et relancer `flutter run`
