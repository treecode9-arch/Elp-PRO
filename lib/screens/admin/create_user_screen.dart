import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../services/user_service.dart';
import '../../services/partenaire_service.dart';
import '../../services/catalogue_service.dart';
import '../../services/stock_gestionnaire_service.dart';
import '../../services/storage_service.dart';
import '../../models/partenaire.dart';
import '../../models/produit_catalogue.dart';
import '../../models/enums.dart';
import '../../config/app_constants.dart';
import '../../utils/helpers.dart';
import '../../widgets/address_autocomplete_field.dart';

class CreateUserScreen extends StatefulWidget {
  const CreateUserScreen({super.key});

  @override
  State<CreateUserScreen> createState() => _CreateUserScreenState();
}

class _CreateUserScreenState extends State<CreateUserScreen> {
  final _formKey = GlobalKey<FormState>();
  final _userService = UserService();
  final _partenaireService = PartenaireService();
  final _catalogueService = CatalogueService();
  final _stockGestionnaireService = StockGestionnaireService();

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  UserRole _selectedRole = UserRole.closeuse;
  List<String> _selectedPartenaireIds = [];
  String? _selectedPays;
  bool _isLoading = false;

  // Photo
  XFile? _pickedImage;
  Uint8List? _pickedImageBytes;

  // Partenaire-specific: frais de stockage
  bool _fraisStockageActif = false;
  final _fraisStockagePctCtrl = TextEditingController(text: '0');

  // Stock initial
  final Map<String, TextEditingController> _stockQtyControllers = {};
  final Map<String, ProduitCatalogue> _cachedProducts = {};

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _addressCtrl.dispose();
    _fraisStockagePctCtrl.dispose();
    for (final c in _stockQtyControllers.values) c.dispose();
    super.dispose();
  }

  bool get _needsPartenaire =>
      _selectedRole == UserRole.closeuse ||
      _selectedRole == UserRole.livreur ||
      _selectedRole == UserRole.gestionnaireStock ||
      _selectedRole == UserRole.secretaire;

  bool get _isPartenaire => _selectedRole == UserRole.partenaire;

  bool get _needsStock =>
      _selectedRole == UserRole.livreur ||
      _selectedRole == UserRole.gestionnaireStock;

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isWide ? null : AppBar(
        title: const Text('Nouvel utilisateur'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0.5,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: Colors.black,
        ),
      ),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 20, vertical: 24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Photo ──
                        Center(
                          child: GestureDetector(
                            onTap: _pickImage,
                            child: Container(
                              width: 96,
                              height: 96,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.fill,
                                image: _pickedImageBytes != null
                                    ? DecorationImage(
                                        image: MemoryImage(_pickedImageBytes!),
                                        fit: BoxFit.cover,
                                      )
                                    : null,
                              ),
                              child: _pickedImageBytes == null
                                  ? const Icon(
                                      Icons.person_rounded,
                                      size: 40,
                                      color: AppColors.quaternaryLabel,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Center(
                          child: GestureDetector(
                            onTap: _pickImage,
                            child: Text(
                              'Ajouter une photo',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),

                        // ── Informations personnelles ──
                        _sectionLabel('Informations personnelles'),
                        const SizedBox(height: 8),
                        _sectionCard([
                          _cleanField(
                            controller: _nameCtrl,
                            label: 'Nom complet',
                            isRequired: true,
                            validator: (v) =>
                                v == null || v.length < 2 ? 'Min 2 caractères' : null,
                          ),
                          _divider(),
                          _cleanField(
                            controller: _emailCtrl,
                            label: 'Email',
                            isRequired: true,
                            keyboardType: TextInputType.emailAddress,
                            validator: (v) =>
                                v == null || !isValidEmail(v) ? 'Email invalide' : null,
                          ),
                          _divider(),
                          _cleanField(
                            controller: _phoneCtrl,
                            label: 'Téléphone',
                            isRequired: true,
                            keyboardType: TextInputType.phone,
                            validator: (v) =>
                                v == null || !isValidPhone(v) ? 'Numéro invalide' : null,
                          ),
                          _divider(),
                          _cleanDropdown<String>(
                            value: _selectedPays,
                            label: 'Pays',
                            hint: 'Sélectionner un pays',
                            isRequired: true,
                            items: AppConstants.paysAfrique
                                .map((p) => DropdownMenuItem(
                                      value: p,
                                      child: Text(p),
                                    ))
                                .toList(),
                            onChanged: (v) => setState(() => _selectedPays = v),
                            validator: (v) => v == null ? 'Pays requis' : null,
                          ),
                        ]),
                        const SizedBox(height: 28),

                        // ── Sécurité ──
                        _sectionLabel('Sécurité'),
                        const SizedBox(height: 8),
                        _sectionCard([
                          _cleanField(
                            controller: _passwordCtrl,
                            label: 'Mot de passe temporaire',
                            isRequired: true,
                            obscureText: true,
                            helperText: '8 car. min, 1 majuscule, 1 chiffre',
                            validator: (v) => v == null || !isValidPassword(v)
                                ? 'Mot de passe non conforme'
                                : null,
                          ),
                        ]),
                        const SizedBox(height: 28),

                        // ── Rôle ──
                        _sectionLabel('Rôle'),
                        const SizedBox(height: 8),
                        _sectionCard([
                          _cleanDropdown<UserRole>(
                            value: _selectedRole,
                            label: 'Fonction',
                            isRequired: true,
                            items: UserRole.values
                                .where((r) => r != UserRole.admin)
                                .map((r) => DropdownMenuItem(
                                      value: r,
                                      child: Text(r.label),
                                    ))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                setState(() {
                                  _selectedRole = v;
                                  if (!_needsPartenaire) _selectedPartenaireIds.clear();
                                });
                              }
                            },
                          ),
                        ]),
                        const SizedBox(height: 28),

                        // ── Partenaires assignés ──
                        if (_needsPartenaire) ...[
                          _sectionLabel('Partenaires assignés'),
                          const SizedBox(height: 8),
                          StreamBuilder<List<Partenaire>>(
                            stream: _partenaireService.getActivePartenaires(),
                            builder: (context, snapshot) {
                              final partenaires = snapshot.data ?? [];
                              return _sectionCard([
                                _multiPartenaireSelector(partenaires),
                              ]);
                            },
                          ),
                          const SizedBox(height: 28),
                        ],

                        // ── Stock initial ──
                        if (_needsStock && _selectedPartenaireIds.isNotEmpty) ...[
                          _sectionLabel('Stock initial (optionnel)'),
                          const SizedBox(height: 8),
                          _stockInitialSection(),
                          const SizedBox(height: 28),
                        ],

                        // ── Détails partenaire ──
                        if (_isPartenaire) ...[
                          _sectionLabel('Détails partenaire'),
                          const SizedBox(height: 8),
                          _sectionCard([
                            AddressAutocompleteField(
                              controller: _addressCtrl,
                              country: AppConstants.countryCodeFromName(_selectedPays).toLowerCase(),
                              validator: (v) => _isPartenaire && (v == null || v.isEmpty)
                                  ? 'Adresse requise'
                                  : null,
                            ),
                            _divider(),
                            _cleanSwitch(
                              title: 'Frais de stockage',
                              subtitle:
                                  '% sur les recettes hebdomadaires livrées',
                              value: _fraisStockageActif,
                              onChanged: (v) =>
                                  setState(() => _fraisStockageActif = v),
                            ),
                            if (_fraisStockageActif) ...[
                              _divider(),
                              _cleanField(
                                controller: _fraisStockagePctCtrl,
                                label: 'Pourcentage',
                                isRequired: true,
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                suffix: '%',
                                validator: (v) {
                                  if (!_fraisStockageActif) return null;
                                  final n = double.tryParse(v ?? '');
                                  if (n == null || n <= 0 || n > 100) {
                                    return 'Entre 0 et 100';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ]),
                          const SizedBox(height: 28),
                        ],

                        // ── CTA ──
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              elevation: 0,
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Créer l\'utilisateur',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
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
            'Nouvel utilisateur',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
          ),
        ],
      ),
    );
  }

  // ── Reusable helpers ──

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.tertiaryLabel,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _sectionCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: children),
    );
  }

  Widget _divider() {
    return const Padding(
      padding: EdgeInsets.only(left: 16),
      child: Divider(height: 0.5, thickness: 0.5, color: AppColors.separator),
    );
  }

  Widget _cleanField({
    required TextEditingController controller,
    required String label,
    bool isRequired = false,
    bool obscureText = false,
    TextInputType? keyboardType,
    String? helperText,
    String? suffix,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.tertiaryLabel,
                ),
              ),
              if (isRequired)
                const Text(
                  ' *',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.error,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            obscureText: obscureText,
            keyboardType: keyboardType,
            validator: validator,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: Colors.black,
            ),
            decoration: InputDecoration(
              suffixText: suffix,
              suffixStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: AppColors.tertiaryLabel,
              ),
              helperText: helperText,
              helperStyle: const TextStyle(
                fontSize: 12,
                color: AppColors.quaternaryLabel,
              ),
              filled: true,
              fillColor: AppColors.secondaryFill,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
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
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.error),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.error, width: 1.5),
              ),
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cleanDropdown<T>({
    required T? value,
    required String label,
    String? hint,
    bool isRequired = false,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
    String? Function(T?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.tertiaryLabel,
                ),
              ),
              if (isRequired)
                const Text(
                  ' *',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.error,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<T>(
            value: value,
            hint: hint != null
                ? Text(hint, style: const TextStyle(color: AppColors.quaternaryLabel))
                : null,
            items: items,
            onChanged: onChanged,
            validator: validator,
            isExpanded: true,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: Colors.black,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.secondaryFill,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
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
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.error),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide:
                    const BorderSide(color: AppColors.error, width: 1.5),
              ),
              isDense: true,
            ),
            icon: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.quaternaryLabel,
            ),
          ),
        ],
      ),
    );
  }

  Widget _cleanSwitch({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.quaternaryLabel,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
            activeTrackColor: AppColors.primary,
          ),
        ],
      ),
    );
  }

  Widget _multiPartenaireSelector(List<Partenaire> partenaires) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Partenaires',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.tertiaryLabel,
                ),
              ),
              const Text(
                ' *',
                style: TextStyle(fontSize: 13, color: AppColors.error),
              ),
              const Spacer(),
              Text(
                '${_selectedPartenaireIds.length} sélectionné(s)',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.quaternaryLabel,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Selected chips
          if (_selectedPartenaireIds.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _selectedPartenaireIds.map((id) {
                final p = partenaires.firstWhere(
                  (p) => p.id == id,
                  orElse: () => Partenaire(
                    id: id,
                    name: id,
                    email: '',
                    phone: '',
                    address: '',
                    createdAt: DateTime.now(),
                    createdBy: '',
                  ),
                );
                return Chip(
                  label: Text(
                    p.name,
                    style: const TextStyle(fontSize: 13),
                  ),
                  deleteIcon: const Icon(Icons.close, size: 16),
                  onDeleted: () {
                    setState(() => _selectedPartenaireIds.remove(id));
                  },
                  backgroundColor: AppColors.primary.withValues(alpha: 0.08),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
          ],
          // Validation message
          if (_needsPartenaire && _selectedPartenaireIds.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text(
                'Sélectionnez au moins un partenaire',
                style: TextStyle(fontSize: 12, color: AppColors.error),
              ),
            ),
          // Checkbox list
          Container(
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              color: AppColors.secondaryFill,
              borderRadius: BorderRadius.circular(10),
            ),
            child: partenaires.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(
                      child: Text(
                        'Aucun partenaire actif',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.quaternaryLabel,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: partenaires.length,
                    separatorBuilder: (_, __) => const Padding(
                      padding: EdgeInsets.only(left: 48),
                      child: Divider(height: 0.5, thickness: 0.5),
                    ),
                    itemBuilder: (context, index) {
                      final p = partenaires[index];
                      final isSelected = _selectedPartenaireIds.contains(p.id);
                      return InkWell(
                        borderRadius: index == 0
                            ? const BorderRadius.vertical(top: Radius.circular(10))
                            : index == partenaires.length - 1
                                ? const BorderRadius.vertical(bottom: Radius.circular(10))
                                : BorderRadius.zero,
                        onTap: () {
                          setState(() {
                            if (isSelected) {
                              _selectedPartenaireIds.remove(p.id);
                            } else {
                              _selectedPartenaireIds.add(p.id);
                            }
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.check_box_rounded
                                    : Icons.check_box_outline_blank_rounded,
                                size: 22,
                                color: isSelected
                                    ? AppColors.primary
                                    : AppColors.quaternaryLabel,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  p.name,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: isSelected
                                        ? AppColors.primary
                                        : Colors.black,
                                  ),
                                ),
                              ),
                              if (isSelected)
                                const Icon(
                                  Icons.check_circle,
                                  size: 18,
                                  color: AppColors.primary,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ── Stock initial widgets ──────────────────────────────────────────────────

  Widget _stockInitialSection() {
    return StreamBuilder<List<Partenaire>>(
      stream: _partenaireService.getActivePartenaires(),
      builder: (context, partSnapshot) {
        final allPartenaires = partSnapshot.data ?? [];
        final selected = allPartenaires
            .where((p) => _selectedPartenaireIds.contains(p.id))
            .toList();
        if (selected.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: selected.map((p) => _stockForPartenaire(p)).toList(),
        );
      },
    );
  }

  Widget _stockForPartenaire(Partenaire partenaire) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: StreamBuilder<List<ProduitCatalogue>>(
        stream: _catalogueService.getProduitsPartenaire(partenaire.id),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          final produits = (snapshot.data ?? [])
              .where((p) => p.stockDisponible > 0)
              .toList();
          if (produits.isEmpty) {
            return _sectionCard([
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Icon(Icons.business_outlined,
                        size: 15, color: AppColors.primary),
                  ),
                  const SizedBox(width: 8),
                  Text(partenaire.name,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  Text('Aucun produit en stock',
                      style: TextStyle(
                          fontSize: 12, color: AppColors.quaternaryLabel)),
                ]),
              ),
            ]);
          }

          for (final p in produits) {
            _cachedProducts[p.id] = p;
          }

          return _sectionCard([
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Icon(Icons.business_outlined,
                      size: 15, color: AppColors.primary),
                ),
                const SizedBox(width: 8),
                Text(partenaire.name,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600)),
              ]),
            ),
            _divider(),
            ...produits.asMap().entries.expand((entry) {
              final p = entry.value;
              _stockQtyControllers.putIfAbsent(
                  p.id, () => TextEditingController());
              return [
                _stockProductRow(p),
                if (entry.key < produits.length - 1) _divider(),
              ];
            }),
          ]);
        },
      ),
    );
  }

  Widget _stockProductRow(ProduitCatalogue p) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.fill,
              borderRadius: BorderRadius.circular(8),
              image: p.photoUrl != null && p.photoUrl!.isNotEmpty
                  ? DecorationImage(
                      image: NetworkImage(p.photoUrl!), fit: BoxFit.cover)
                  : null,
            ),
            child: p.photoUrl == null || p.photoUrl!.isEmpty
                ? const Icon(Icons.inventory_2_outlined,
                    size: 20, color: AppColors.quaternaryLabel)
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.nom,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w500)),
                Text('Dispo: ${p.stockDisponible}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.quaternaryLabel)),
              ],
            ),
          ),
          SizedBox(
            width: 80,
            child: TextFormField(
              controller: _stockQtyControllers[p.id],
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15),
              decoration: InputDecoration(
                hintText: '0',
                hintStyle: const TextStyle(color: AppColors.quaternaryLabel),
                filled: true,
                fillColor: AppColors.secondaryFill,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                isDense: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (image != null) {
      final bytes = await image.readAsBytes();
      setState(() {
        _pickedImage = image;
        _pickedImageBytes = bytes;
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_needsPartenaire && _selectedPartenaireIds.isEmpty) {
      showSnackBar(context, 'Sélectionnez au moins un partenaire', isError: true);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final adminId = context.read<AppState>().userId;

      // Upload photo if picked
      String? photoUrl;
      if (_pickedImageBytes != null) {
        photoUrl = await StorageService.uploadImage(
          _pickedImageBytes!,
          fileName: _pickedImage?.name,
        );
      }

      if (_isPartenaire) {
        final partenaire = Partenaire(
          id: '',
          name: _nameCtrl.text.trim(),
          email: _emailCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          address: _addressCtrl.text.trim(),
          logoUrl: photoUrl,
          country: AppConstants.countryCodeFromName(_selectedPays),
          fraisStockageActif: _fraisStockageActif,
          fraisStockagePourcentage: _fraisStockageActif
              ? (double.tryParse(_fraisStockagePctCtrl.text) ?? 0)
              : 0,
          createdAt: DateTime.now(),
          createdBy: adminId,
        );

        await _partenaireService.createPartenaire(
          partenaire,
          _passwordCtrl.text,
          adminId,
        );
      } else {
        final userId = await _userService.createUser(
          email: _emailCtrl.text.trim(),
          password: _passwordCtrl.text,
          displayName: _nameCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          role: _selectedRole,
          partenaireIds: _selectedPartenaireIds,
          createdBy: adminId,
          photoUrl: photoUrl,
          pays: _selectedPays,
        );

        // Assign initial stock if any quantities were entered
        if (_needsStock) {
          await _assignInitialStock(userId, adminId);
        }
      }

      if (mounted) {
        showSnackBar(context, 'Utilisateur créé avec succès');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        showSnackBar(context, 'Erreur: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _assignInitialStock(String userId, String adminId) async {
    final firestore = FirebaseFirestore.instance;
    final now = DateTime.now();

    for (final entry in _stockQtyControllers.entries) {
      final produitId = entry.key;
      final qty = int.tryParse(entry.value.text) ?? 0;
      if (qty <= 0) continue;

      final product = _cachedProducts[produitId];
      if (product == null) continue;

      if (_selectedRole == UserRole.gestionnaireStock) {
        await _stockGestionnaireService.allocateStock(
          gestionnaireId: userId,
          partenaireId: product.partenaireId,
          produitId: produitId,
          produitNom: product.nom,
          produitPhotoUrl: product.photoUrl ?? '',
          quantite: qty,
          adminId: adminId,
        );
      } else if (_selectedRole == UserRole.livreur) {
        final docId = '${userId}_$produitId';
        await firestore
            .collection(AppConstants.stockLivreursCollection)
            .doc(docId)
            .set({
          'livreurId': userId,
          'partenaireId': product.partenaireId,
          'produitId': produitId,
          'produitNom': product.nom,
          'quantite': qty,
          'quantiteReservee': 0,
          'seuilAlerte': 5,
          'isProduitDeleted': false,
          'updatedAt': Timestamp.fromDate(now),
        });
        await firestore
            .collection(AppConstants.produitsCollection)
            .doc(produitId)
            .update({
          'stockDisponible': FieldValue.increment(-qty),
        });
      }
    }
  }
}
