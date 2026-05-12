@echo off
echo Correction des appels CommandeService...

REM Correction livreur_dashboard.dart - ligne 1209
powershell -Command "(Get-Content 'lib\screens\livreur\livreur_dashboard.dart') -replace 'failureReason: selectedReason!,\s+failureComment:', 'failureReason: selectedReason!,^n                            commande: c,^n                            failureComment:' | Set-Content 'lib\screens\livreur\livreur_dashboard.dart'"

REM Correction livreur_dashboard.dart - ligne 1287  
powershell -Command "(Get-Content 'lib\screens\livreur\livreur_dashboard.dart') -replace 'paymentStatus: paymentStatus,\s+\);', 'paymentStatus: paymentStatus,^n        commande: commande,^n      );' | Set-Content 'lib\screens\livreur\livreur_dashboard.dart'"

REM Correction livreur_dashboard.dart - ligne 1435
powershell -Command "(Get-Content 'lib\screens\livreur\livreur_dashboard.dart') -replace 'markAsRefused\(\s+commandeId: commande\.id,\s+userId: userId,\s+failureReason: selectedReason!,\s+failureComment:', 'markAsRefused(^n                    commandeId: commande.id,^n                    userId: userId,^n                    failureReason: selectedReason!,^n                    commande: commande,^n                    failureComment:' | Set-Content 'lib\screens\livreur\livreur_dashboard.dart'"

REM Correction livreur_dashboard.dart - ligne 1442
powershell -Command "(Get-Content 'lib\screens\livreur\livreur_dashboard.dart') -replace 'markTentativeEchouee\(\s+commandeId: commande\.id,\s+userId: userId,\s+failureReason: selectedReason!,\s+failureComment: commentCtrl\.text\.trim\(\),\s+scheduledRetryDate:', 'markTentativeEchouee(^n                    commandeId: commande.id,^n                    userId: userId,^n                    failureReason: selectedReason!,^n                    commande: commande,^n                    failureComment: commentCtrl.text.trim(),^n                    scheduledRetryDate:' | Set-Content 'lib\screens\livreur\livreur_dashboard.dart'"

REM Correction livreur_dashboard.dart - ligne 1599
powershell -Command "(Get-Content 'lib\screens\livreur\livreur_dashboard.dart') -replace 'markAsReturned\(\s+commandeId: commande\.id,\s+userId: userId,\s+failureReason:', 'markAsReturned(^n      commandeId: commande.id,^n      userId: userId,^n      commande: commande,^n      failureReason:' | Set-Content 'lib\screens\livreur\livreur_dashboard.dart'"

echo Corrections terminées!
pause
