import 'package:flutter/material.dart';
import '../../config/app_constants.dart';
import '../../services/zone_service.dart';
import '../../models/zone.dart';
import '../../utils/helpers.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';

class ManageZonesScreen extends StatefulWidget {
  const ManageZonesScreen({super.key});

  @override
  State<ManageZonesScreen> createState() => _ManageZonesScreenState();
}

class _ManageZonesScreenState extends State<ManageZonesScreen> {
  final ZoneService _zoneService = ZoneService();
  String _selectedCountryFilter = 'ALL';

  static const _countryOptions = [
    {'code': 'ALL', 'label': 'Tous'},
    {'code': 'SN', 'label': '🇸🇳 Sénégal'},
    {'code': 'GN', 'label': '🇬🇳 Guinée'},
  ];

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isWide ? null : AppBar(title: const Text('Zones de livraison')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showZoneDialog(),
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(),
          // Country filter chips
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 8),
            child: Row(
              children: _countryOptions.map((opt) {
                final isSelected = _selectedCountryFilter == opt['code'];
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(opt['label']!),
                    selected: isSelected,
                    onSelected: (_) => setState(() => _selectedCountryFilter = opt['code']!),
                    selectedColor: AppColors.primary.withValues(alpha: 0.12),
                    checkmarkColor: AppColors.primary,
                    labelStyle: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                      color: isSelected ? AppColors.primary : AppColors.label,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: StreamBuilder<List<DeliveryZone>>(
        stream: _selectedCountryFilter == 'ALL'
            ? _zoneService.getAllZones()
            : _zoneService.getZonesByCountry(_selectedCountryFilter),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final zones = snapshot.data ?? [];
          if (zones.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.map_outlined, size: 64, color: AppColors.quaternaryLabel),
                  const SizedBox(height: 16),
                  const Text(
                    'Aucune zone de livraison',
                    style: TextStyle(fontSize: 18, color: AppColors.tertiaryLabel),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Appuyez sur + pour créer une zone',
                    style: TextStyle(color: AppColors.quaternaryLabel),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: EdgeInsets.all(isWide ? 32 : 16),
            itemCount: zones.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final zone = zones[index];
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _showZoneDialog(zone: zone),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.location_on_outlined,
                          color: AppColors.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              zone.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                                fontSize: 16,
                                letterSpacing: -0.41,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Livraison: ${zone.defaultDeliveryFee.toStringAsFixed(0)} ${zone.currency} · Expédition: ${zone.defaultShippingFee.toStringAsFixed(0)} ${zone.currency}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.tertiaryLabel,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Text(
                                  '${zone.quartiers.length} quartiers',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.quaternaryLabel,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: AppColors.fill,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    zone.country,
                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.tertiaryLabel),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (value) {
                          if (value == 'edit') {
                            _showZoneDialog(zone: zone);
                          } else if (value == 'delete') {
                            _confirmDelete(zone);
                          }
                        },
                        icon: Icon(Icons.more_vert, color: AppColors.quaternaryLabel, size: 20),
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(Icons.edit_outlined, size: 18),
                                SizedBox(width: 8),
                                Text('Modifier'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(Icons.delete_outline, size: 18, color: AppColors.error),
                                SizedBox(width: 8),
                                Text(
                                  'Supprimer',
                                  style: TextStyle(color: AppColors.error),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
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
            'Zones de livraison',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
          ),
        ],
      ),
    );
  }

  void _showZoneDialog({DeliveryZone? zone}) {
    final nameCtrl = TextEditingController(text: zone?.name ?? '');
    final feeCtrl = TextEditingController(
      text: zone?.defaultDeliveryFee.toStringAsFixed(0) ?? '',
    );
    final shippingFeeCtrl = TextEditingController(
      text: zone?.defaultShippingFee.toStringAsFixed(0) ?? '',
    );
    final quartiersCtrl = TextEditingController(
      text: (zone?.quartiers ?? const []).join('\n'),
    );
    String selectedCountry = zone?.country ?? (_selectedCountryFilter == 'ALL' ? 'SN' : _selectedCountryFilter);
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(zone == null ? 'Nouvelle zone' : 'Modifier la zone'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedCountry,
                  decoration: InputDecoration(
                    labelText: 'Pays',
                    filled: true,
                    fillColor: AppColors.secondaryFill,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'SN', child: Text('🇸🇳 Sénégal (FCFA)')),
                    DropdownMenuItem(value: 'GN', child: Text('🇬🇳 Guinée (GNF)')),
                  ],
                  onChanged: zone != null ? null : (v) {
                    if (v != null) setDialogState(() => selectedCountry = v);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: nameCtrl,
                  style: const TextStyle(fontSize: 16, color: AppColors.label),
                  decoration: InputDecoration(
                    labelText: 'Nom de la zone',
                    hintText: 'Ex: Dakar Plateau, Almadies...',
                    filled: true,
                    fillColor: AppColors.secondaryFill,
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
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Nom requis' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: feeCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 16, color: AppColors.label),
                  decoration: InputDecoration(
                    labelText: 'Frais de livraison (${AppConstants.currencyForCountry(selectedCountry)})',
                    hintText: selectedCountry == 'GN' ? 'Ex: 25000' : 'Ex: 800',
                    filled: true,
                    fillColor: AppColors.secondaryFill,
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
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                  validator: (v) {
                    final n = double.tryParse(v ?? '');
                    return n == null || n < 0 ? 'Montant invalide' : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: shippingFeeCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 16, color: AppColors.label),
                  decoration: InputDecoration(
                    labelText: "Frais d'expédition (${AppConstants.currencyForCountry(selectedCountry)})",
                    hintText: selectedCountry == 'GN' ? 'Ex: 30000' : 'Ex: 1200',
                    filled: true,
                    fillColor: AppColors.secondaryFill,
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
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                  validator: (v) {
                    final n = double.tryParse(v ?? '');
                    return n == null || n < 0 ? 'Montant invalide' : null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: quartiersCtrl,
                  minLines: 3,
                  maxLines: 8,
                  style: const TextStyle(fontSize: 14, color: AppColors.label),
                  decoration: InputDecoration(
                    labelText: 'Quartiers (un par ligne ou séparés par virgule)',
                    hintText: 'Ex:\nplateau\nmedina\nfann residence\nmermoz',
                    helperText: 'Utilisés pour détecter automatiquement la zone depuis une adresse',
                    helperMaxLines: 2,
                    alignLabelWithHint: true,
                    filled: true,
                    fillColor: AppColors.secondaryFill,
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
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
              ],
            ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => isSaving = true);

                      try {
                        final parsedQuartiers = quartiersCtrl.text
                            .split(RegExp(r'[\n,;]'))
                            .map((s) => s.trim().toLowerCase())
                            .where((s) => s.isNotEmpty)
                            .toSet()
                            .toList();
                        if (zone == null) {
                          final adminId = context.read<AppState>().userId;
                          await _zoneService.createZone(
                            DeliveryZone(
                              id: '',
                              name: nameCtrl.text.trim(),
                              country: selectedCountry,
                              currency: AppConstants.currencyForCountry(selectedCountry),
                              defaultDeliveryFee: double.parse(
                                feeCtrl.text.trim(),
                              ),
                              defaultShippingFee: double.parse(
                                shippingFeeCtrl.text.trim(),
                              ),
                              quartiers: parsedQuartiers,
                              createdAt: DateTime.now(),
                              createdBy: adminId,
                            ),
                          );
                        } else {
                          await _zoneService.updateZone(zone.id, {
                            'name': nameCtrl.text.trim(),
                            'defaultDeliveryFee': double.parse(
                              feeCtrl.text.trim(),
                            ),
                            'defaultShippingFee': double.parse(
                              shippingFeeCtrl.text.trim(),
                            ),
                            'quartiers': parsedQuartiers,
                          });
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showSnackBar(
                            context,
                            zone == null
                                ? 'Zone créée avec succès'
                                : 'Zone modifiée',
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          showSnackBar(context, 'Erreur: $e', isError: true);
                        }
                      }
                    },
              child: Text(zone == null ? 'Créer' : 'Enregistrer'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(DeliveryZone zone) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la zone ?'),
        content: Text('Voulez-vous supprimer la zone "${zone.name}" ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () async {
              await _zoneService.deleteZone(zone.id);
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) showSnackBar(context, 'Zone supprimée');
            },
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }
}
