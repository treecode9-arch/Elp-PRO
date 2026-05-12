import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../services/user_service.dart';
import '../../services/partenaire_service.dart';
import '../../models/user.dart';
import '../../models/partenaire.dart';
import '../../models/enums.dart';
import '../../services/storage_service.dart';
import '../../utils/helpers.dart';
import '../../config/app_constants.dart';
import '../../widgets/address_autocomplete_field.dart';
import 'multi_partner_assignments_screen.dart';

class ManageUsersScreen extends StatefulWidget {
  final AppUser user;
  const ManageUsersScreen({super.key, required this.user});

  @override
  State<ManageUsersScreen> createState() => _ManageUsersScreenState();
}

class _ManageUsersScreenState extends State<ManageUsersScreen> {
  final _userService = UserService();
  final _partenaireService = PartenaireService();
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _addressCtrl;

  bool _isEditing = false;
  bool _isSaving = false;
  XFile? _pickedImage;
  Uint8List? _pickedImageBytes;
  Partenaire? _partenaireData;
  StreamSubscription<Partenaire?>? _partenaireSub;
  StreamSubscription<AppUser?>? _userSub;
  AppUser? _liveUser;
  String? _selectedPays;

  // Partenaire-specific: frais de stockage
  bool _fraisStockageActif = false;
  late TextEditingController _fraisStockagePctCtrl;

  @override
  void initState() {
    super.initState();
    final u = widget.user;
    _nameCtrl = TextEditingController(text: u.displayName);
    _phoneCtrl = TextEditingController(text: u.phone);
    _emailCtrl = TextEditingController(text: u.email);
    _addressCtrl = TextEditingController();
    _fraisStockagePctCtrl = TextEditingController(text: '0');
    _selectedPays = u.pays;

    if (u.role == UserRole.partenaire) {
      _startPartenaireStream(u.id);
    }
    _startUserStream(u);
  }

  void _startPartenaireStream(String partenaireId) {
    _partenaireSub?.cancel();
    _partenaireSub = _partenaireService.watchPartenaireById(partenaireId).listen((p) {
      if (!mounted) return;
      setState(() {
        _partenaireData = p;
        if (p != null && !_isEditing) {
          _addressCtrl.text = p.address;
          _nameCtrl.text = p.name;
          _fraisStockageActif = p.fraisStockageActif;
          _fraisStockagePctCtrl.text = p.fraisStockagePourcentage.toStringAsFixed(2);
        }
      });
    });
  }

  void _startUserStream(AppUser u) {
    _userSub?.cancel();
    _userSub = _userService.streamUserByRole(u.id, u.role).listen((updated) {
      if (!mounted || updated == null) return;
      setState(() {
        _liveUser = updated;
        if (!_isEditing) {
          _nameCtrl.text = updated.displayName;
          _phoneCtrl.text = updated.phone;
          _emailCtrl.text = updated.email;
          _selectedPays = updated.pays;
        }
      });
    });
  }

  @override
  void dispose() {
    _partenaireSub?.cancel();
    _userSub?.cancel();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _fraisStockagePctCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final u = widget.user;

      // Upload photo if picked
      String? newPhotoUrl;
      if (_pickedImageBytes != null) {
        newPhotoUrl = await StorageService.uploadImage(
          _pickedImageBytes!,
          fileName: _pickedImage?.name,
        );
      }

      if (u.role == UserRole.partenaire) {
        final data = <String, dynamic>{
          'name': _nameCtrl.text.trim(),
          'displayName': _nameCtrl.text.trim(),
          'phone': _phoneCtrl.text.trim(),
          'address': _addressCtrl.text.trim(),
          'pays': _selectedPays,
          'country': AppConstants.countryCodeFromName(_selectedPays),
          'fraisStockageActif': _fraisStockageActif,
          'fraisStockagePourcentage': _fraisStockageActif
              ? (double.tryParse(_fraisStockagePctCtrl.text) ?? 0)
              : 0,
        };
        if (newPhotoUrl != null) data['photoUrl'] = newPhotoUrl;
        await _partenaireService.updatePartenaire(u.id, data);
      } else {
        final data = <String, dynamic>{
          'displayName': _nameCtrl.text.trim(),
          'phone': _phoneCtrl.text.trim(),
          'pays': _selectedPays,
        };
        if (newPhotoUrl != null) data['photoUrl'] = newPhotoUrl;
        await _userService.updateUserProfile(u.id, u.role, data);
      }

      if (mounted) {
        setState(() {
          _isEditing = false;
          _isSaving = false;
        });
        showSnackBar(context, 'Utilisateur mis à jour');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        showSnackBar(context, 'Erreur: $e');
      }
    }
  }

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  Widget build(BuildContext context) {
    final u = _liveUser ?? widget.user;
    final isWide = _isWide;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isWide ? null : AppBar(
        title: Text(u.displayName),
        actions: _buildActions(u),
      ),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(u),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Avatar + role
                        Center(
                          child: Column(
                            children: [
                              GestureDetector(
                                onTap: _isEditing ? _pickImage : null,
                                child: Stack(
                                  children: [
                                    Container(
                                      width: 80,
                                      height: 80,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: AppColors.primary.withValues(alpha: 0.1),
                                        image: _pickedImageBytes != null
                                            ? DecorationImage(
                                                image: MemoryImage(_pickedImageBytes!),
                                                fit: BoxFit.cover,
                                              )
                                            : u.photoUrl != null && u.photoUrl!.isNotEmpty
                                                ? DecorationImage(
                                                    image: NetworkImage(u.photoUrl!),
                                                    fit: BoxFit.cover,
                                                  )
                                                : null,
                                      ),
                                      child: _pickedImageBytes == null &&
                                              (u.photoUrl == null || u.photoUrl!.isEmpty)
                                          ? Center(
                                              child: Text(
                                                u.displayName.isNotEmpty
                                                    ? u.displayName[0].toUpperCase()
                                                    : '?',
                                                style: const TextStyle(
                                                  fontSize: 32,
                                                  fontWeight: FontWeight.w600,
                                                  color: AppColors.primary,
                                                ),
                                              ),
                                            )
                                          : null,
                                    ),
                                    if (_isEditing)
                                      Positioned(
                                        bottom: 0,
                                        right: 0,
                                        child: Container(
                                          width: 28,
                                          height: 28,
                                          decoration: BoxDecoration(
                                            color: AppColors.primary,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.camera_alt_outlined,
                                            size: 14,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  u.role.label,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Informations principales
                        _sectionLabel('Informations'),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              _appleField(
                                label: 'Nom',
                                controller: _nameCtrl,
                                enabled: _isEditing,
                                validator: (v) =>
                                    v == null || v.isEmpty ? 'Requis' : null,
                              ),
                              const Padding(
                                padding: EdgeInsets.only(left: 16),
                                child: Divider(height: 0.5, thickness: 0.5),
                              ),
                              _appleField(
                                label: 'Email',
                                controller: _emailCtrl,
                                enabled: false,
                              ),
                              const Padding(
                                padding: EdgeInsets.only(left: 16),
                                child: Divider(height: 0.5, thickness: 0.5),
                              ),
                              _appleField(
                                label: 'Téléphone',
                                controller: _phoneCtrl,
                                enabled: _isEditing,
                                validator: (v) =>
                                    v == null || v.isEmpty ? 'Requis' : null,
                              ),
                              const Padding(
                                padding: EdgeInsets.only(left: 16),
                                child: Divider(height: 0.5, thickness: 0.5),
                              ),
                              _appleDropdown<String>(
                                label: 'Pays',
                                value: _selectedPays,
                                enabled: _isEditing,
                                hint: 'Sélectionner un pays',
                                items: AppConstants.paysAfrique
                                    .map((p) => DropdownMenuItem(
                                          value: p,
                                          child: Text(p),
                                        ))
                                    .toList(),
                                onChanged: (v) => setState(() => _selectedPays = v),
                              ),
                              if (u.role == UserRole.partenaire) ...[
                                const Padding(
                                  padding: EdgeInsets.only(left: 16),
                                  child: Divider(height: 0.5, thickness: 0.5),
                                ),
                                if (_partenaireData == null)
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: Center(
                                      child: SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      ),
                                    ),
                                  )
                                else if (_isEditing)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    child: AddressAutocompleteField(
                                      controller: _addressCtrl,
                                      country: (_partenaireData?.country ?? 'SN').toLowerCase(),
                                    ),
                                  )
                                else
                                  _appleField(
                                    label: 'Adresse',
                                    controller: _addressCtrl,
                                    enabled: false,
                                  ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Frais de stockage (partenaire only)
                        if (u.role == UserRole.partenaire) ...[
                          _sectionLabel('Frais de stockage'),
                          const SizedBox(height: 8),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'Activer les frais de stockage',
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w400,
                                                letterSpacing: -0.41,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '% sur les recettes hebdomadaires',
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: AppColors.quaternaryLabel,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Switch.adaptive(
                                        value: _fraisStockageActif,
                                        onChanged: _isEditing
                                            ? (v) => setState(() => _fraisStockageActif = v)
                                            : null,
                                        activeTrackColor: AppColors.primary,
                                      ),
                                    ],
                                  ),
                                ),
                                if (_fraisStockageActif) ...[
                                  const Padding(
                                    padding: EdgeInsets.only(left: 16),
                                    child: Divider(height: 0.5, thickness: 0.5),
                                  ),
                                  _appleField(
                                    label: 'Pourcentage',
                                    controller: _fraisStockagePctCtrl,
                                    enabled: _isEditing,
                                    suffix: '%',
                                    keyboardType: const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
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
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],

                        // Partenaire assignment
                        if (u.role == UserRole.closeuse ||
                            u.role == UserRole.livreur ||
                            u.role == UserRole.gestionnaireStock ||
                            u.role == UserRole.secretaire) ...[
                          _sectionLabel('Assignation partenaire'),
                          const SizedBox(height: 8),
                          StreamBuilder<List<Partenaire>>(
                            stream: _partenaireService.getActivePartenaires(),
                            builder: (context, snapshot) {
                              final partenaires = snapshot.data ?? [];
                              final byId = {for (final p in partenaires) p.id: p};
                              final assignedIds = u.partenaireIds;
                              final actifIds = u.partenaireActifIds;

                              return Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 30,
                                            height: 30,
                                            decoration: BoxDecoration(
                                              color: AppColors.primary.withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(7),
                                            ),
                                            child: const Icon(Icons.business_outlined, size: 17, color: AppColors.primary),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  assignedIds.isEmpty
                                                      ? 'Aucun partenaire assigné'
                                                      : '${assignedIds.length} partenaire(s)',
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w500,
                                                    letterSpacing: -0.41,
                                                  ),
                                                ),
                                                if (actifIds.isNotEmpty)
                                                  Text(
                                                    'Actif(s): ${actifIds.map((id) => byId[id]?.name ?? id).join(', ')}',
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color: AppColors.tertiaryLabel,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (assignedIds.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                        child: Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: assignedIds.map((id) {
                                            final name = byId[id]?.name ?? id;
                                            final isActive = actifIds.contains(id);
                                            return Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                              decoration: BoxDecoration(
                                                color: isActive
                                                    ? AppColors.success.withValues(alpha: 0.1)
                                                    : AppColors.secondaryFill,
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    isActive ? Icons.check_circle_outline : Icons.business_outlined,
                                                    size: 14,
                                                    color: isActive ? AppColors.success : AppColors.tertiaryLabel,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    name,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                                                      color: isActive ? AppColors.success : AppColors.tertiaryLabel,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                    if (assignedIds.isEmpty)
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                        child: Text(
                                          'Utilisez "Assignations multi" pour ajouter des partenaires.',
                                          style: TextStyle(fontSize: 13, color: AppColors.quaternaryLabel),
                                        ),
                                      ),
                                    const Padding(
                                      padding: EdgeInsets.only(left: 16),
                                      child: Divider(height: 0.5, thickness: 0.5),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.end,
                                        children: [
                                          TextButton(
                                            onPressed: _openMultiAssignmentsScreen,
                                            child: const Text('Assignations multi'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 24),
                        ],

                        // Statut du compte
                        _sectionLabel('Statut du compte'),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              _InfoRow(
                                icon: u.isActive ? Icons.check_circle_outline : Icons.cancel_outlined,
                                iconColor: u.isActive ? AppColors.success : AppColors.error,
                                text: u.isActive ? 'Actif' : 'Bloqué',
                              ),
                              if (u.isLocked) ...[
                                const Padding(
                                  padding: EdgeInsets.only(left: 16),
                                  child: Divider(height: 0.5, thickness: 0.5),
                                ),
                                _InfoRow(
                                  icon: Icons.lock_outline,
                                  iconColor: AppColors.warning,
                                  text: 'Compte verrouillé',
                                ),
                              ],
                              const Padding(
                                padding: EdgeInsets.only(left: 16),
                                child: Divider(height: 0.5, thickness: 0.5),
                              ),
                              _InfoRow(
                                icon: Icons.error_outline,
                                text: 'Tentatives échouées: ${u.failedLoginAttempts}',
                              ),
                              if (u.lastLogin != null) ...[
                                const Padding(
                                  padding: EdgeInsets.only(left: 16),
                                  child: Divider(height: 0.5, thickness: 0.5),
                                ),
                                _InfoRow(
                                  icon: Icons.access_time_outlined,
                                  text: 'Dernière connexion: ${formatDate(u.lastLogin!)}',
                                ),
                              ],
                              const Padding(
                                padding: EdgeInsets.only(left: 16),
                                child: Divider(height: 0.5, thickness: 0.5),
                              ),
                              _InfoRow(
                                icon: Icons.calendar_today_outlined,
                                text: 'Créé le: ${formatDate(u.createdAt)}',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Actions
                        _sectionLabel('Actions'),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              _AppleActionRow(
                                icon: u.isActive ? Icons.block_outlined : Icons.check_circle_outline,
                                iconColor: u.isActive ? AppColors.error : AppColors.success,
                                label: u.isActive ? 'Bloquer le compte' : 'Activer le compte',
                                onTap: () async {
                                  final adminId = context.read<AppState>().userId;
                                  await _userService.toggleUserActive(
                                    u.id,
                                    !u.isActive,
                                    u.role,
                                    adminId,
                                  );
                                  if (mounted) {
                                    showSnackBar(
                                      context,
                                      u.isActive ? 'Compte bloqué' : 'Compte activé',
                                    );
                                    Navigator.pop(context);
                                  }
                                },
                              ),
                              if (u.isLocked) ...[
                                const Padding(
                                  padding: EdgeInsets.only(left: 52),
                                  child: Divider(height: 0.5, thickness: 0.5),
                                ),
                                _AppleActionRow(
                                  icon: Icons.lock_open_outlined,
                                  iconColor: AppColors.warning,
                                  label: 'Déverrouiller le compte',
                                  onTap: () async {
                                    final adminId = context.read<AppState>().userId;
                                    await _userService.unlockUser(u.id, u.role, adminId);
                                    if (mounted) {
                                      showSnackBar(context, 'Compte déverrouillé');
                                      Navigator.pop(context);
                                    }
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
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

  List<Widget> _buildActions(AppUser u) {
    if (!_isEditing)
      return [
        IconButton(
          icon: const Icon(Icons.edit_outlined),
          tooltip: 'Modifier',
          onPressed: () => setState(() => _isEditing = true),
        ),
      ];
    return [
      IconButton(
        icon: const Icon(Icons.close),
        tooltip: 'Annuler',
        onPressed: () {
          _nameCtrl.text = u.displayName;
          _phoneCtrl.text = u.phone;
          _emailCtrl.text = u.email;
          _selectedPays = u.pays;
          _pickedImage = null;
          _pickedImageBytes = null;
          if (_partenaireData != null) {
            _addressCtrl.text = _partenaireData!.address;
            _fraisStockageActif = _partenaireData!.fraisStockageActif;
            _fraisStockagePctCtrl.text = _partenaireData!
                .fraisStockagePourcentage
                .toStringAsFixed(2);
          }
          setState(() => _isEditing = false);
        },
      ),
      IconButton(
        icon: _isSaving
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.check),
        tooltip: 'Enregistrer',
        onPressed: _isSaving ? null : _saveChanges,
      ),
    ];
  }

  Widget _buildDesktopHeader(AppUser u) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(32, 16, 16, 12),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              u.displayName,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
            ),
          ),
          ..._buildActions(u),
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

  void _openMultiAssignmentsScreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MultiPartnerAssignmentsScreen(
          initialRole: (_liveUser ?? widget.user).role,
          initialUser: _liveUser ?? widget.user,
        ),
      ),
    );
  }

  Widget _appleField({
    required String label,
    required TextEditingController controller,
    bool enabled = true,
    String? suffix,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: enabled ? AppColors.tertiaryLabel : AppColors.quaternaryLabel,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            enabled: enabled,
            validator: validator,
            keyboardType: keyboardType,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: enabled ? AppColors.label : AppColors.tertiaryLabel,
            ),
            decoration: InputDecoration(
              suffixText: suffix,
              filled: true,
              fillColor: enabled ? AppColors.secondaryFill : AppColors.fill,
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
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
              ),
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }

  Widget _appleDropdown<T>({
    required String label,
    required T? value,
    bool enabled = true,
    String? hint,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: enabled ? AppColors.tertiaryLabel : AppColors.quaternaryLabel,
            ),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<T>(
            value: value,
            hint: hint != null
                ? Text(hint, style: const TextStyle(color: AppColors.quaternaryLabel))
                : null,
            items: items,
            onChanged: enabled ? onChanged : null,
            isExpanded: true,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: enabled ? AppColors.label : AppColors.tertiaryLabel,
            ),
            decoration: InputDecoration(
              filled: true,
              fillColor: enabled ? AppColors.secondaryFill : AppColors.fill,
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
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide.none,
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

}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String text;
  const _InfoRow({required this.icon, required this.text, this.iconColor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: (iconColor ?? AppColors.tertiaryLabel).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 17, color: iconColor ?? AppColors.tertiaryLabel),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w400,
                letterSpacing: -0.41,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AppleActionRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;

  const _AppleActionRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(icon, size: 17, color: iconColor),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w400,
                  letterSpacing: -0.41,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.quaternaryLabel, size: 20),
          ],
        ),
      ),
    );
  }
}
