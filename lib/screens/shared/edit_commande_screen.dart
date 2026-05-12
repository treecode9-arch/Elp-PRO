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
import '../../models/zone.dart';
import '../../config/app_constants.dart';
import '../../widgets/address_autocomplete_field.dart';
import '../../widgets/common_widgets.dart';
import '../../utils/helpers.dart';

class EditCommandeScreen extends StatefulWidget {
  final Commande commande;

  const EditCommandeScreen({super.key, required this.commande});

  @override
  State<EditCommandeScreen> createState() => _EditCommandeScreenState();
}

class _EditCommandeScreenState extends State<EditCommandeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _commandeService = CommandeService();
  final _catalogueService = CatalogueService();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _phone2Ctrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _landmarkCtrl;
  late final TextEditingController _quantityCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _deliveryFeeCtrl;
  late final TextEditingController _shippingFeeCtrl;
  late final TextEditingController _noteCtrl;

  String? _selectedZoneId;
  ProduitCatalogue? _selectedProduct;
  DeliveryFeeChargedTo _deliveryFeeChargedTo = DeliveryFeeChargedTo.client;
  DeliveryFeeChargedTo _shippingFeeChargedTo = DeliveryFeeChargedTo.client;
  bool _skipShippingFee = false;
  bool _forceSkipShipping = false;

  bool _isSaving = false;
  List<DeliveryZone> _zones = [];
  String _partenaireCountry = 'SN';

  @override
  void initState() {
    super.initState();
    final c = widget.commande;
    _nameCtrl = TextEditingController(text: c.client.name);
    _phoneCtrl = TextEditingController(text: c.client.phone);
    _phone2Ctrl = TextEditingController(text: c.client.phoneSecondary ?? '');
    _addressCtrl = TextEditingController(text: c.client.address);
    _landmarkCtrl = TextEditingController(text: c.client.landmark ?? '');
    _quantityCtrl = TextEditingController(text: c.quantity.toString());
    _priceCtrl = TextEditingController(text: c.price.toStringAsFixed(0));
    _deliveryFeeCtrl = TextEditingController(
      text: c.deliveryFee.toStringAsFixed(0),
    );
    _shippingFeeCtrl = TextEditingController(
      text: c.shippingFee.toStringAsFixed(0),
    );
    _noteCtrl = TextEditingController(text: c.note ?? '');
    _selectedZoneId = c.zoneId;
    _deliveryFeeChargedTo = c.deliveryFeeChargedTo;
    _shippingFeeChargedTo = c.shippingFeeChargedTo;
    _skipShippingFee = c.shippingFee <= 0;

    // Fetch partenaire country then load zones filtered by country
    PartenaireService().getPartenaireById(c.partenaireId).then((p) {
      final country = p?.country ?? 'SN';
      if (!mounted) return;
      setState(() => _partenaireCountry = country);
      ZoneService().getZonesByCountry(country).first.then((zones) {
        if (mounted) {
          setState(() {
            _zones = zones;
            // Check if initial zone is local
            if (_selectedZoneId != null) {
              final matching = zones.where((z) => z.id == _selectedZoneId);
              if (matching.isNotEmpty && _isLocalZone(matching.first.name)) {
                _forceSkipShipping = true;
                _skipShippingFee = true;
              }
            }
          });
        }
      });
    });
    _addressCtrl.addListener(_onAddressChanged);
  }

  @override
  void dispose() {
    _addressCtrl.removeListener(_onAddressChanged);
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _phone2Ctrl.dispose();
    _addressCtrl.dispose();
    _landmarkCtrl.dispose();
    _quantityCtrl.dispose();
    _priceCtrl.dispose();
    _deliveryFeeCtrl.dispose();
    _shippingFeeCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _onAddressChanged() {
    if (_zones.isEmpty) return;
    final detected = detectZoneFromAddress(_addressCtrl.text, _zones);
    if (detected != null && detected.id != _selectedZoneId) {
      setState(() {
        _selectedZoneId = detected.id;
        _deliveryFeeCtrl.text = detected.defaultDeliveryFee.toStringAsFixed(0);
        final isLocal = _isLocalZone(detected.name);
        _forceSkipShipping = isLocal;
        if (isLocal) {
          _skipShippingFee = true;
          _shippingFeeCtrl.text = '0';
        } else {
          _shippingFeeCtrl.text = _skipShippingFee
              ? '0'
              : detected.defaultShippingFee.toStringAsFixed(0);
        }
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedZoneId == null) {
      showSnackBar(context, 'Veuillez sélectionner une zone', isError: true);
      return;
    }
    final userRole = context.read<AppState>().currentUser?.role ?? UserRole.closeuse;
    final canEditProduct = userRole == UserRole.admin;
    if (canEditProduct && _selectedProduct == null) {
      showSnackBar(context, 'Veuillez sélectionner un produit', isError: true);
      return;
    }

    setState(() => _isSaving = true);

    try {
      final isPartenaire =
          context.read<AppState>().userRole == UserRole.partenaire;
      final price = canEditProduct
          ? double.parse(_priceCtrl.text)
          : widget.commande.price;
      final deliveryFee = (isPartenaire || !canEditProduct)
          ? widget.commande.deliveryFee
          : (double.tryParse(_deliveryFeeCtrl.text) ?? 0);
      final shippingFee = (isPartenaire || !canEditProduct)
          ? widget.commande.shippingFee
          : (_skipShippingFee
                ? 0.0
                : (double.tryParse(_shippingFeeCtrl.text) ?? 0));
      final quantity = canEditProduct
          ? int.parse(_quantityCtrl.text)
          : widget.commande.quantity;
      final deliveryFeeChargedTo = (isPartenaire || !canEditProduct)
          ? widget.commande.deliveryFeeChargedTo
          : _deliveryFeeChargedTo;
      final shippingFeeChargedTo = (isPartenaire || !canEditProduct)
          ? widget.commande.shippingFeeChargedTo
          : _shippingFeeChargedTo;
      final totalAmount =
          price * quantity +
          (deliveryFeeChargedTo == DeliveryFeeChargedTo.client
              ? deliveryFee
              : 0) +
          (shippingFeeChargedTo == DeliveryFeeChargedTo.client
              ? shippingFee
              : 0);
      final userId = context.read<AppState>().userId;
      final userRole = context.read<AppState>().currentUser?.role ?? UserRole.closeuse;

      await _commandeService.editCommande(
        commandeId: widget.commande.id,
        userId: userId,
        userRole: userRole,
        client: ClientInfo(
          name: _nameCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          phoneSecondary: _phone2Ctrl.text.trim().isEmpty
              ? null
              : _phone2Ctrl.text.trim(),
          address: _addressCtrl.text.trim(),
          landmark: _landmarkCtrl.text.trim().isEmpty
              ? null
              : _landmarkCtrl.text.trim(),
        ),
        produitId: canEditProduct ? _selectedProduct!.id : widget.commande.produitId,
        produitNom: canEditProduct ? _selectedProduct!.nom : widget.commande.produitNom,
        produitPhotoUrl: canEditProduct ? _selectedProduct!.photoUrl : widget.commande.produitPhotoUrl,
        quantity: quantity,
        price: price,
        deliveryFee: deliveryFee,
        deliveryFeeChargedTo: deliveryFeeChargedTo,
        shippingFee: shippingFee,
        shippingFeeChargedTo: shippingFeeChargedTo,
        totalAmount: totalAmount,
        zoneId: _selectedZoneId!,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      );

      if (mounted) {
        showSnackBar(context, 'Commande modifiée avec succès');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        showSnackBar(context, 'Erreur: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  Widget build(BuildContext context) {
    final userRole = context.watch<AppState>().userRole;
    final isPartenaire = userRole == UserRole.partenaire;
    final isAdmin = userRole == UserRole.admin;
    final canEditProduct = isAdmin; // seul l'admin peut modifier produit/prix/frais
    final isWide = _isWide;

    return Scaffold(
      appBar: isWide ? null : AppBar(title: const Text('Modifier la commande')),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            isWide ? 32 : 16,
            16,
            isWide ? 32 : 16,
            MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Client ──────────────────────────────────────────────
              Text(
                'Informations client',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom du client *',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    v == null || v.length < 2 ? 'Min 2 caractères' : null,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Téléphone client *',
                  prefixIcon: Icon(Icons.phone),
                ),
                validator: (v) =>
                    v == null || !isValidPhone(v) ? 'Numéro invalide' : null,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _phone2Ctrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Téléphone secondaire',
                  prefixIcon: Icon(Icons.phone_forwarded),
                ),
              ),
              const SizedBox(height: 12),

              AddressAutocompleteField(
                controller: _addressCtrl,
                labelText: 'Adresse de livraison *',
                country: _partenaireCountry.toLowerCase(),
                validator: (v) =>
                    v == null || v.isEmpty ? 'Adresse requise' : null,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _landmarkCtrl,
                decoration: const InputDecoration(
                  labelText: 'Point de repère',
                  prefixIcon: Icon(Icons.pin_drop_outlined),
                ),
              ),
              const SizedBox(height: 20),

              // ── Commande ─────────────────────────────────────────────
              Text(
                'Commande',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),

              // Zone
              StreamBuilder<List<DeliveryZone>>(
                stream: ZoneService().getZonesByCountry(_partenaireCountry),
                builder: (context, snapshot) {
                  final zones = snapshot.data ?? [];
                  return DropdownButtonFormField<String>(
                    key: ValueKey(
                      'zone_${_selectedZoneId ?? 'none'}_${zones.length}',
                    ),
                    isExpanded: true,
                    value: zones.any((z) => z.id == _selectedZoneId)
                        ? _selectedZoneId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Zone *',
                      prefixIcon: Icon(Icons.map),
                    ),
                    items: zones
                        .map(
                          (z) => DropdownMenuItem(
                            value: z.id,
                            child: Text(z.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      setState(() {
                        _selectedZoneId = v;
                        if (v != null) {
                          final zone = zones.firstWhere((z) => z.id == v);
                          _deliveryFeeCtrl.text = zone.defaultDeliveryFee
                              .toStringAsFixed(0);
                          final isLocal = _isLocalZone(zone.name);
                          _forceSkipShipping = isLocal;
                          if (isLocal) {
                            _skipShippingFee = true;
                            _shippingFeeCtrl.text = '0';
                          } else {
                            _shippingFeeCtrl.text = _skipShippingFee
                                ? '0'
                                : zone.defaultShippingFee.toStringAsFixed(0);
                          }
                        }
                      });
                    },
                    validator: (v) => v == null ? 'Zone requise' : null,
                  );
                },
              ),
              const SizedBox(height: 12),

              // Produit — visible uniquement pour admin
              if (canEditProduct) ...[
                StreamBuilder<List<ProduitCatalogue>>(
                  stream: _catalogueService.getProduitsPartenaire(
                    widget.commande.partenaireId,
                  ),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const LinearProgressIndicator();
                    }
                    final produits = snapshot.data ?? [];

                    // pre-select produit matching commande on first data
                    if (_selectedProduct == null && produits.isNotEmpty) {
                      final match = produits.where(
                        (p) => p.id == widget.commande.produitId,
                      );
                      if (match.isNotEmpty) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) {
                            setState(() => _selectedProduct = match.first);
                          }
                        });
                      }
                    }

                    if (produits.isEmpty) {
                      return const Text(
                        'Aucun produit actif dans le catalogue',
                        style: TextStyle(color: Colors.red),
                      );
                    }
                    return Column(
                      children: [
                        DropdownButtonFormField<ProduitCatalogue>(
                          key: ValueKey(
                            'product_${_selectedProduct?.id ?? 'none'}_${produits.length}',
                          ),
                          value:
                              _selectedProduct != null &&
                                  produits.any((p) => p.id == _selectedProduct!.id)
                              ? produits.firstWhere(
                                  (p) => p.id == _selectedProduct!.id,
                                )
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Produit *',
                            prefixIcon: Icon(Icons.shopping_bag),
                          ),
                          items: produits
                              .map(
                                (p) => DropdownMenuItem(
                                  value: p,
                                  child: Text(
                                    '${p.nom} (stock: ${p.stockDisponible})',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            setState(() {
                              _selectedProduct = v;
                              if (v != null) {
                                _priceCtrl.text = v.prix.toStringAsFixed(0);
                              }
                            });
                          },
                          validator: (v) => v == null ? 'Produit requis' : null,
                        ),
                        const SizedBox(height: 10),
                        _SelectedProductPreview(
                          productId: _selectedProduct?.id ?? widget.commande.produitId,
                          photoUrl:
                              _selectedProduct?.photoUrl ?? widget.commande.produitPhotoUrl,
                          name: _selectedProduct?.nom ?? widget.commande.produitNom,
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],

              if (!isPartenaire && canEditProduct) ...[
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: _skipShippingFee,
                  title: const Text("Ne pas appliquer les frais d'expédition"),
                  subtitle: const Text(
                    "L'entrepôt→zone ne sera pas facturé sur cette commande.",
                  ),
                  onChanged: _forceSkipShipping
                      ? null
                      : (value) {
                          setState(() {
                            _skipShippingFee = value;
                            if (_skipShippingFee) {
                              _shippingFeeCtrl.text = '0';
                            } else if (_selectedZoneId != null) {
                              final selectedZone = _zones.where(
                                (zone) => zone.id == _selectedZoneId,
                              );
                              if (selectedZone.isNotEmpty) {
                                _shippingFeeCtrl.text = selectedZone
                                    .first
                                    .defaultShippingFee
                                    .toStringAsFixed(0);
                              }
                            }
                          });
                        },
                ),
                const SizedBox(height: 12),

                // Frais à la charge de (expédition)
                DropdownButtonFormField<DeliveryFeeChargedTo>(
                  key: ValueKey(
                    'shippingCharged_${_shippingFeeChargedTo.name}',
                  ),
                  value: _shippingFeeChargedTo,
                  decoration: const InputDecoration(
                    labelText: "Frais d'expédition (entrepôt→zone) *",
                    prefixIcon: Icon(Icons.local_shipping_outlined),
                  ),
                  items: DeliveryFeeChargedTo.values
                      .map(
                        (v) => DropdownMenuItem(value: v, child: Text(v.label)),
                      )
                      .toList(),
                  onChanged: _skipShippingFee
                      ? null
                      : (v) {
                          if (v != null) {
                            setState(() => _shippingFeeChargedTo = v);
                          }
                        },
                ),
                const SizedBox(height: 12),

                // Frais à la charge de (livraison)
                DropdownButtonFormField<DeliveryFeeChargedTo>(
                  key: ValueKey(
                    'deliveryCharged_${_deliveryFeeChargedTo.name}',
                  ),
                  value: _deliveryFeeChargedTo,
                  decoration: const InputDecoration(
                    labelText: 'Frais de livraison (livreur→client) *',
                    prefixIcon: Icon(Icons.two_wheeler),
                  ),
                  items: DeliveryFeeChargedTo.values
                      .map(
                        (v) => DropdownMenuItem(value: v, child: Text(v.label)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _deliveryFeeChargedTo = v);
                  },
                ),
                const SizedBox(height: 12),
              ],

              if (canEditProduct) ...[
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _quantityCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Quantité *',
                        ),
                        validator: (v) {
                          final q = int.tryParse(v ?? '');
                          return q == null || q < 1 ? 'Min 1' : null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Prix (FCFA) *',
                        ),
                        validator: (v) {
                          final p = double.tryParse(v ?? '');
                          return p == null || p <= 0 ? 'Prix invalide' : null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
              ],

              if (!isPartenaire && canEditProduct) ...[
                TextFormField(
                  controller: _deliveryFeeCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Frais de livraison (FCFA) *',
                    prefixIcon: Icon(Icons.two_wheeler),
                  ),
                ),
                const SizedBox(height: 12),

                TextFormField(
                  controller: _shippingFeeCtrl,
                  enabled: !_skipShippingFee,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: "Frais d'expédition (FCFA) *",
                    prefixIcon: Icon(Icons.local_shipping_outlined),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              TextFormField(
                controller: _noteCtrl,
                maxLines: 2,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Note / commentaire',
                  prefixIcon: Icon(Icons.note),
                ),
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _submit,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: Text(_isSaving ? 'Enregistrement…' : 'Enregistrer'),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
              ),
            ),
          ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          const Text(
            'Modifier la commande',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
          ),
        ],
      ),
    );
  }

  bool _isLocalZone(String zoneName) {
    final n = zoneName.trim().toLowerCase();
    return n.startsWith('zone 1') || n.startsWith('zone 2') || n.startsWith('zone 3');
  }
}

class _SelectedProductPreview extends StatelessWidget {
  final String? productId;
  final String? photoUrl;
  final String name;

  const _SelectedProductPreview({
    required this.productId,
    required this.photoUrl,
    required this.name,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.separator),
      ),
      child: Row(
        children: [
          ProductThumbnail(
            productId: productId,
            photoUrl: photoUrl,
            size: 56,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
