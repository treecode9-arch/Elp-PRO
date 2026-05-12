import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../services/commande_service.dart';
import '../../services/catalogue_service.dart';
import '../../services/partenaire_service.dart';
import '../../services/zone_service.dart';
import '../../models/commande.dart';
import '../../models/enums.dart';
import '../../models/produit_catalogue.dart';
import '../../models/partenaire.dart';
import '../../models/zone.dart';
import '../../utils/helpers.dart';
import '../../config/app_constants.dart';
import '../../widgets/address_autocomplete_field.dart';

class AdminLigneDialogEntry {
  ProduitCatalogue? selectedProduct;
  final TextEditingController quantityCtrl;
  final TextEditingController priceCtrl;

  AdminLigneDialogEntry({
    this.selectedProduct,
    required this.quantityCtrl,
    required this.priceCtrl,
  });
}

mixin AdminCreateCommandeMixin<T extends StatefulWidget> on State<T> {
  CommandeService get commandeService;
  CatalogueService get catalogueService;
  PartenaireService get partenaireService;

  void showAdminCreateCommandeDialog() {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final phone2Ctrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final landmarkCtrl = TextEditingController();
    final deliveryFeeCtrl = TextEditingController(text: '0');
    final shippingFeeCtrl = TextEditingController(text: '0');
    final noteCtrl = TextEditingController();
    String? selectedPartenaireId;
    String partenaireCountry = 'SN';
    String? selectedZoneId;
    DeliveryFeeChargedTo selectedDeliveryFeeChargedTo =
        DeliveryFeeChargedTo.client;
    DeliveryFeeChargedTo selectedShippingFeeChargedTo =
        DeliveryFeeChargedTo.client;
    bool skipShippingFee = false;
    bool forceSkipShipping = false;
    bool forceApplyShipping = false;
    bool forceDeliveryToPartenaire = false;

    final lignes = <AdminLigneDialogEntry>[];

    List<DeliveryZone> dialogZones = [];
    void Function(void Function())? dialogSetState;

    addressCtrl.addListener(() {
      if (dialogSetState == null || dialogZones.isEmpty) return;
      final detected = detectZoneFromAddress(addressCtrl.text, dialogZones);
      if (detected != null && detected.id != selectedZoneId) {
        dialogSetState!(() {
          selectedZoneId = detected.id;
          deliveryFeeCtrl.text = detected.defaultDeliveryFee.toStringAsFixed(0);
          final isLocal = _isLocalZone(detected.name);
          final isZone4 = _isZone4(detected.name);
          forceSkipShipping = isLocal;
          forceApplyShipping = isZone4;
          if (isLocal) {
            skipShippingFee = true;
            shippingFeeCtrl.text = '0';
          } else {
            if (isZone4) skipShippingFee = false;
            shippingFeeCtrl.text = skipShippingFee
                ? '0'
                : detected.defaultShippingFee.toStringAsFixed(0);
          }
          forceDeliveryToPartenaire = _isPartnerDeliveryZone(detected.name);
          if (forceDeliveryToPartenaire) {
            selectedDeliveryFeeChargedTo = DeliveryFeeChargedTo.partenaire;
          }
        });
      }
    });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            dialogSetState = setDialogState;
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
                left: 16,
                right: 16,
                top: 8,
              ),
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Handle
                      Center(
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Nouvelle commande',
                            style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.41),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 22),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // ── Section Partenaire ──────────────────────────────
                      _sectionLbl('PARTENAIRE'),
                      const SizedBox(height: 6),
                      StreamBuilder<List<Partenaire>>(
                        stream: partenaireService.getActivePartenaires(),
                        builder: (context, snap) {
                          final all = snap.data ?? const <Partenaire>[];
                          return DropdownButtonFormField<String>(
                            key: ValueKey(
                                'admin_partner_$selectedPartenaireId'),
                            value: selectedPartenaireId,
                            isExpanded: true,
                            decoration: _fieldDeco(
                                Icons.business_outlined, 'Partenaire *'),
                            items: all
                                .map((p) => DropdownMenuItem(
                                    value: p.id, child: Text(p.name)))
                                .toList(),
                            onChanged: (v) {
                              setDialogState(() {
                                selectedPartenaireId = v;
                                final p = all.where((p) => p.id == v).firstOrNull;
                                partenaireCountry = p?.country ?? 'SN';
                                selectedZoneId = null;
                                dialogZones = [];
                                lignes.clear();
                              });
                            },
                            validator: (v) =>
                                v == null ? 'Partenaire requis' : null,
                          );
                        },
                      ),
                      const SizedBox(height: 16),

                      // ── Section Client ──────────────────────────────────
                      _sectionLbl('CLIENT'),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: nameCtrl,
                        decoration: _fieldDeco(
                            Icons.person_outline, 'Nom du client *'),
                        validator: (v) => v == null || v.length < 2
                            ? 'Min 2 caractères'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration:
                                  _fieldDeco(Icons.phone, 'Téléphone *'),
                              validator: (v) =>
                                  v == null || !isValidPhone(v)
                                      ? 'Numéro invalide'
                                      : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: phone2Ctrl,
                              keyboardType: TextInputType.phone,
                              decoration: _fieldDeco(
                                  Icons.phone_forwarded, 'Tél. secondaire'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      AddressAutocompleteField(
                        controller: addressCtrl,
                        labelText: 'Adresse de livraison *',
                        country: partenaireCountry.toLowerCase(),
                        validator: (v) => v == null || v.isEmpty
                            ? 'Adresse requise'
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: landmarkCtrl,
                        decoration: _fieldDeco(
                            Icons.pin_drop_outlined, 'Point de repère'),
                      ),
                      const SizedBox(height: 16),

                      // ── Section Produits (multi-lignes) ────────────────
                      _sectionLbl('PRODUITS'),
                      const SizedBox(height: 6),
                      // Zone selector
                      StreamBuilder<List<DeliveryZone>>(
                        stream: ZoneService().getZonesByCountry(partenaireCountry),
                        builder: (context, snapshot) {
                          final zones = snapshot.data ?? [];
                          if (zones.isNotEmpty &&
                              dialogZones.length != zones.length) {
                            dialogZones = zones;
                            // Re-attempt zone detection when zones arrive and address is already filled
                            if (addressCtrl.text.length >= 3 && selectedZoneId == null) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                final detected = detectZoneFromAddress(addressCtrl.text, zones);
                                if (detected != null && detected.id != selectedZoneId) {
                                  setDialogState(() {
                                    selectedZoneId = detected.id;
                                    deliveryFeeCtrl.text = detected.defaultDeliveryFee.toStringAsFixed(0);
                                    final isLocal = _isLocalZone(detected.name);
                                    final isZone4 = _isZone4(detected.name);
                                    forceSkipShipping = isLocal;
                                    forceApplyShipping = isZone4;
                                    if (isLocal) {
                                      skipShippingFee = true;
                                      shippingFeeCtrl.text = '0';
                                    } else {
                                      if (isZone4) skipShippingFee = false;
                                      shippingFeeCtrl.text = skipShippingFee
                                          ? '0'
                                          : detected.defaultShippingFee.toStringAsFixed(0);
                                    }
                                    forceDeliveryToPartenaire = _isPartnerDeliveryZone(detected.name);
                                    if (forceDeliveryToPartenaire) {
                                      selectedDeliveryFeeChargedTo = DeliveryFeeChargedTo.partenaire;
                                    }
                                  });
                                }
                              });
                            }
                          }
                          return DropdownButtonFormField<String>(
                            key: ValueKey(
                                'zone_${selectedZoneId ?? 'none'}_${zones.length}'),
                            isExpanded: true,
                            value: zones.any((z) => z.id == selectedZoneId)
                                ? selectedZoneId
                                : null,
                            decoration:
                                _fieldDeco(Icons.map_outlined, 'Zone *'),
                            items: zones
                                .map((z) => DropdownMenuItem(
                                    value: z.id, child: Text(z.name)))
                                .toList(),
                            onChanged: (v) {
                              setDialogState(() {
                                selectedZoneId = v;
                                final zone =
                                    zones.firstWhere((z) => z.id == v);
                                deliveryFeeCtrl.text = zone
                                    .defaultDeliveryFee
                                    .toStringAsFixed(0);
                                final isLocal = _isLocalZone(zone.name);
                                final isZone4 = _isZone4(zone.name);
                                forceSkipShipping = isLocal;
                                forceApplyShipping = isZone4;
                                if (isLocal) {
                                  skipShippingFee = true;
                                  shippingFeeCtrl.text = '0';
                                } else {
                                  if (isZone4) skipShippingFee = false;
                                  shippingFeeCtrl.text = skipShippingFee
                                      ? '0'
                                      : zone.defaultShippingFee
                                          .toStringAsFixed(0);
                                }
                                forceDeliveryToPartenaire = _isPartnerDeliveryZone(zone.name);
                                if (forceDeliveryToPartenaire) {
                                  selectedDeliveryFeeChargedTo = DeliveryFeeChargedTo.partenaire;
                                }
                              });
                            },
                            validator: (v) =>
                                v == null ? 'Zone requise' : null,
                          );
                        },
                      ),
                      const SizedBox(height: 10),

                      // Product lignes list
                      if (selectedPartenaireId != null)
                        StreamBuilder<List<ProduitCatalogue>>(
                          stream: catalogueService
                              .getProduitsPartenaire(selectedPartenaireId!),
                          builder: (context, snapshot) {
                            if (snapshot.connectionState ==
                                    ConnectionState.waiting &&
                                !snapshot.hasData) {
                              return const SizedBox(
                                  height: 32,
                                  child: Center(
                                      child:
                                          CupertinoActivityIndicator()));
                            }
                            final produits = snapshot.data ?? [];
                            if (produits.isEmpty) {
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.error
                                      .withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.info_outline,
                                        size: 18, color: AppColors.error),
                                    SizedBox(width: 8),
                                    Expanded(
                                        child: Text(
                                            'Aucun produit dans le catalogue',
                                            style: TextStyle(
                                                fontSize: 13,
                                                color: AppColors.error))),
                                  ],
                                ),
                              );
                            }

                            return Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                ...lignes.asMap().entries.map((entry) {
                                  final i = entry.key;
                                  final ligne = entry.value;
                                  return _buildAdminLigneCard(
                                    ctx: ctx,
                                    index: i,
                                    ligne: ligne,
                                    produits: produits,
                                    onRemove: () => setDialogState(
                                        () => lignes.removeAt(i)),
                                    onUpdate: () =>
                                        setDialogState(() {}),
                                  );
                                }),

                                OutlinedButton.icon(
                                  onPressed: () {
                                    setDialogState(() {
                                      lignes.add(AdminLigneDialogEntry(
                                        quantityCtrl:
                                            TextEditingController(
                                                text: '1'),
                                        priceCtrl:
                                            TextEditingController(),
                                      ));
                                    });
                                  },
                                  icon: const Icon(Icons.add, size: 18),
                                  label:
                                      const Text('Ajouter un produit'),
                                  style: OutlinedButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(10)),
                                  ),
                                ),

                                if (lignes.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary
                                          .withValues(alpha: 0.06),
                                      borderRadius:
                                          BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          '${lignes.length} produit${lignes.length > 1 ? 's' : ''}',
                                          style: const TextStyle(
                                              fontSize: 13,
                                              color: AppColors
                                                  .tertiaryLabel),
                                        ),
                                        Text(
                                          formatCurrency(
                                              lignes.fold<double>(0,
                                                  (sum, l) {
                                            final p = double.tryParse(
                                                    l.priceCtrl.text) ??
                                                0;
                                            final q = int.tryParse(l
                                                    .quantityCtrl
                                                    .text) ??
                                                0;
                                            return sum + (p * q);
                                          })),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 16,
                                              color: AppColors.primary),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                      const SizedBox(height: 16),

                      // ── Section Frais ──────────────────────────────────
                      _sectionLbl('FRAIS'),
                      const SizedBox(height: 6),
                      CupertinoListTile(
                        padding: EdgeInsets.zero,
                        title: const Text(
                            "Ne pas appliquer les frais d'expédition",
                            style: TextStyle(fontSize: 13)),
                        additionalInfo: CupertinoSwitch(
                          value: skipShippingFee,
                          onChanged: (forceSkipShipping || forceApplyShipping)
                              ? null
                              : (value) {
                                  setDialogState(() {
                                    skipShippingFee = value;
                                    if (skipShippingFee) {
                                      shippingFeeCtrl.text = '0';
                                    } else if (selectedZoneId != null) {
                                      final matchingZones = dialogZones
                                          .where((z) => z.id == selectedZoneId);
                                      if (matchingZones.isNotEmpty) {
                                        shippingFeeCtrl.text = matchingZones
                                            .first.defaultShippingFee
                                            .toStringAsFixed(0);
                                      }
                                    }
                                  });
                                },
                        ),
                      ),
                      const SizedBox(height: 6),

                      DropdownButtonFormField<DeliveryFeeChargedTo>(
                        key: ValueKey(
                            'shipping_${selectedShippingFeeChargedTo.name}_$skipShippingFee'),
                        value: selectedShippingFeeChargedTo,
                        decoration: _fieldDeco(Icons.local_shipping_outlined,
                            "Expédition (entrepôt→zone) *"),
                        items: DeliveryFeeChargedTo.values
                            .map((v) => DropdownMenuItem(
                                value: v, child: Text(v.label)))
                            .toList(),
                        onChanged: skipShippingFee
                            ? null
                            : (v) {
                                if (v != null) {
                                  selectedShippingFeeChargedTo = v;
                                }
                              },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: shippingFeeCtrl,
                        enabled: !skipShippingFee,
                        keyboardType: TextInputType.number,
                        decoration:
                            _fieldDeco(null, "Frais d'expédition (FCFA) *"),
                      ),
                      const SizedBox(height: 10),

                      DropdownButtonFormField<DeliveryFeeChargedTo>(
                        key: ValueKey(
                            'delivery_${selectedDeliveryFeeChargedTo.name}_$forceDeliveryToPartenaire'),
                        value: selectedDeliveryFeeChargedTo,
                        decoration: _fieldDeco(
                            Icons.two_wheeler, 'Livraison (livreur→client) *'),
                        items: DeliveryFeeChargedTo.values
                            .map((v) => DropdownMenuItem(
                                value: v, child: Text(v.label)))
                            .toList(),
                        onChanged: forceDeliveryToPartenaire
                            ? null
                            : (v) {
                                if (v != null) selectedDeliveryFeeChargedTo = v;
                              },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: deliveryFeeCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            _fieldDeco(null, 'Frais de livraison (FCFA) *'),
                      ),
                      const SizedBox(height: 16),

                      // ── Section Note ───────────────────────────────────
                      _sectionLbl('NOTE'),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: noteCtrl,
                        maxLines: 2,
                        maxLength: 500,
                        decoration: _fieldDeco(
                            Icons.note_outlined, 'Commentaire (optionnel)'),
                      ),
                      const SizedBox(height: 20),

                      // ── Submit ─────────────────────────────────────────
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () => _submitAdminCommande(
                            ctx,
                            formKey,
                            nameCtrl: nameCtrl,
                            phoneCtrl: phoneCtrl,
                            phone2Ctrl: phone2Ctrl,
                            addressCtrl: addressCtrl,
                            landmarkCtrl: landmarkCtrl,
                            lignes: lignes,
                            partenaireId: selectedPartenaireId,
                            deliveryFeeChargedTo:
                                selectedDeliveryFeeChargedTo,
                            shippingFeeChargedTo:
                                selectedShippingFeeChargedTo,
                            skipShippingFee: skipShippingFee,
                            deliveryFeeCtrl: deliveryFeeCtrl,
                            shippingFeeCtrl: shippingFeeCtrl,
                            noteCtrl: noteCtrl,
                            zoneId: selectedZoneId,
                          ),
                          style: ElevatedButton.styleFrom(
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Créer la commande',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.41)),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAdminLigneCard({
    required BuildContext ctx,
    required int index,
    required AdminLigneDialogEntry ligne,
    required List<ProduitCatalogue> produits,
    required VoidCallback onRemove,
    required VoidCallback onUpdate,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
            color: AppColors.quaternaryLabel.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Produit ${index + 1}',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.tertiaryLabel),
              ),
              if (index > 0)
                IconButton(
                  icon: const Icon(Icons.close,
                      size: 18, color: AppColors.error),
                  onPressed: onRemove,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<ProduitCatalogue>(
            value: produits.contains(ligne.selectedProduct)
                ? ligne.selectedProduct
                : null,
            isExpanded: true,
            decoration:
                _fieldDeco(Icons.shopping_bag_outlined, 'Produit *'),
            items: produits
                .map((p) => DropdownMenuItem(
                    value: p,
                    child:
                        Text('${p.nom} (stock: ${p.stockDisponible})')))
                .toList(),
            onChanged: (v) {
              ligne.selectedProduct = v;
              if (v != null) {
                ligne.priceCtrl.text = v.prix.toStringAsFixed(0);
              }
              onUpdate();
            },
            validator: (v) => v == null ? 'Produit requis' : null,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: ligne.quantityCtrl,
                  keyboardType: TextInputType.number,
                  decoration: _fieldDeco(null, 'Quantité *'),
                  validator: (v) {
                    final q = int.tryParse(v ?? '');
                    return q == null || q < 1 ? 'Min 1' : null;
                  },
                  onChanged: (_) => onUpdate(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: ligne.priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      _fieldDeco(null, 'Prix unitaire (FCFA) *'),
                  validator: (v) {
                    final p = double.tryParse(v ?? '');
                    return p == null || p <= 0 ? 'Prix invalide' : null;
                  },
                  onChanged: (_) => onUpdate(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _fieldDeco(IconData? icon, String label) {
    return InputDecoration(
      labelText: label,
      prefixIcon: icon != null ? Icon(icon, size: 20) : null,
      filled: true,
      fillColor: Colors.grey.shade50,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: AppColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
    );
  }

  Widget _sectionLbl(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.tertiaryLabel,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Future<void> _submitAdminCommande(
    BuildContext ctx,
    GlobalKey<FormState> formKey, {
    required TextEditingController nameCtrl,
    required TextEditingController phoneCtrl,
    required TextEditingController phone2Ctrl,
    required TextEditingController addressCtrl,
    required TextEditingController landmarkCtrl,
    required List<AdminLigneDialogEntry> lignes,
    required String? partenaireId,
    required DeliveryFeeChargedTo deliveryFeeChargedTo,
    required DeliveryFeeChargedTo shippingFeeChargedTo,
    required bool skipShippingFee,
    required TextEditingController deliveryFeeCtrl,
    required TextEditingController shippingFeeCtrl,
    required TextEditingController noteCtrl,
    required String? zoneId,
  }) async {
    if (!formKey.currentState!.validate() ||
        zoneId == null ||
        partenaireId == null ||
        lignes.isEmpty) {
      if (lignes.isEmpty && mounted) {
        showSnackBar(context, 'Ajoutez au moins un produit', isError: true);
      }
      return;
    }

    for (final ligne in lignes) {
      if (ligne.selectedProduct == null) {
        if (mounted) {
          showSnackBar(context, 'Sélectionnez un produit pour chaque ligne',
              isError: true);
        }
        return;
      }
    }

    final appState = context.read<AppState>();
    final deliveryFee = double.tryParse(deliveryFeeCtrl.text) ?? 0;
    final shippingFee =
        skipShippingFee ? 0.0 : (double.tryParse(shippingFeeCtrl.text) ?? 0);
    final charged = deliveryFeeChargedTo;
    final shippingCharged = shippingFeeChargedTo;

    final commandeLignes = lignes.map((l) {
      final q = int.parse(l.quantityCtrl.text);
      final prixUnitaire = double.parse(l.priceCtrl.text);
      return LigneCommande(
        produitId: l.selectedProduct!.id,
        produitNom: l.selectedProduct!.nom,
        produitPhotoUrl: l.selectedProduct!.photoUrl,
        quantite: q,
        prixUnitaire: prixUnitaire,
      );
    }).toList();

    final sousTotal =
        commandeLignes.fold<double>(0, (sum, l) => sum + l.sousTotal);
    final totalAmount = sousTotal +
        (charged == DeliveryFeeChargedTo.client ? deliveryFee : 0) +
        (shippingCharged == DeliveryFeeChargedTo.client ? shippingFee : 0);
    final now = DateTime.now();

    final commande = Commande(
      id: '',
      partenaireId: partenaireId,
      closeuseId: appState.userId,
      closeuseNom: 'Admin',
      client: ClientInfo(
        name: nameCtrl.text.trim(),
        phone: phoneCtrl.text.trim(),
        phoneSecondary:
            phone2Ctrl.text.trim().isNotEmpty ? phone2Ctrl.text.trim() : null,
        address: addressCtrl.text.trim(),
        landmark: landmarkCtrl.text.trim().isNotEmpty
            ? landmarkCtrl.text.trim()
            : null,
      ),
      lignes: commandeLignes,
      legacyProduitId: commandeLignes.first.produitId,
      legacyProduitNom: commandeLignes.first.produitNom,
      legacyProduitPhotoUrl: commandeLignes.first.produitPhotoUrl,
      legacyQuantity: commandeLignes.fold(0, (sum, l) => sum + l.quantite),
      legacyPrice: sousTotal,
      deliveryFee: deliveryFee,
      deliveryFeeChargedTo: charged,
      shippingFee: shippingFee,
      shippingFeeChargedTo: shippingCharged,
      totalAmount: totalAmount,
      zoneId: zoneId,
      note: noteCtrl.text.trim().isNotEmpty ? noteCtrl.text.trim() : null,
      createdAt: now,
      updatedAt: now,
    );

    try {
      await commandeService.createCommande(commande, appState.userId);
      if (ctx.mounted) Navigator.pop(ctx);
      if (mounted) showSnackBar(context, 'Commande créée avec succès');
    } catch (e) {
      if (mounted) showSnackBar(context, 'Erreur: $e', isError: true);
    }
  }

  bool _isLocalZone(String zoneName) {
    final n = zoneName.trim().toLowerCase();
    return n.startsWith('zone 1') || n.startsWith('zone 2') || n.startsWith('zone 3');
  }

  bool _isPartnerDeliveryZone(String zoneName) {
    final n = zoneName.trim().toLowerCase();
    return n.startsWith('zone 1') ||
        n.startsWith('zone 2') ||
        n.startsWith('zone 3') ||
        n.startsWith('zone 4');
  }

  bool _isZone4(String zoneName) {
    return zoneName.trim().toLowerCase().startsWith('zone 4');
  }
}
