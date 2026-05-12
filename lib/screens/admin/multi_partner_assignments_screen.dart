import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/app_constants.dart';
import '../../models/enums.dart';
import '../../models/partenaire.dart';
import '../../models/user.dart';
import '../../providers/app_state.dart';
import '../../services/partenaire_service.dart';
import '../../services/user_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

class MultiPartnerAssignmentsScreen extends StatefulWidget {
  final UserRole? initialRole;
  final AppUser? initialUser;

  const MultiPartnerAssignmentsScreen({
    super.key,
    this.initialRole,
    this.initialUser,
  });

  @override
  State<MultiPartnerAssignmentsScreen> createState() =>
      _MultiPartnerAssignmentsScreenState();
}

class _MultiPartnerAssignmentsScreenState
    extends State<MultiPartnerAssignmentsScreen> {
  static const _supportedRoles = [
    UserRole.closeuse,
    UserRole.livreur,
    UserRole.gestionnaireStock,
    UserRole.secretaire,
  ];

  final _userService = UserService();
  final _partenaireService = PartenaireService();

  UserRole _selectedRole = UserRole.closeuse;
  String? _selectedUserId;
  final Set<String> _selectedPartenaireIds = <String>{};
  final Set<String> _selectedActifIds = <String>{};
  bool _isSaving = false;

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  void initState() {
    super.initState();
    final initialRole = widget.initialRole;
    if (initialRole != null && _supportedRoles.contains(initialRole)) {
      _selectedRole = initialRole;
    }
    final initialUser = widget.initialUser;
    if (initialUser != null && _supportedRoles.contains(initialUser.role)) {
      _selectedRole = initialUser.role;
      _seedFromUser(initialUser);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isWide ? null : AppBar(
        title: const Text('Assignations multi'),
        actions: [
          TextButton.icon(
            onPressed: _isSaving ? null : _saveAssignments,
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: const Text('Enregistrer'),
          ),
        ],
      ),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: StreamBuilder<List<Partenaire>>(
        stream: _partenaireService.getActivePartenaires(),
        builder: (context, partenaireSnapshot) {
          if (partenaireSnapshot.connectionState == ConnectionState.waiting) {
            return const LoadingWidget();
          }
          final partenaires = partenaireSnapshot.data ?? [];
          if (partenaires.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.business_outlined,
              title: 'Aucun partenaire actif',
              subtitle: 'Activez un partenaire avant de faire des assignations.',
            );
          }
          return StreamBuilder<List<AppUser>>(
            stream: _userService.getUsersByRole(_selectedRole),
            builder: (context, userSnapshot) {
              if (userSnapshot.connectionState == ConnectionState.waiting) {
                return const LoadingWidget();
              }
              final users = userSnapshot.data ?? [];
              final selectedUser = users
                  .where((u) => u.id == _selectedUserId)
                  .firstOrNull;

              return ListView(
                padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 20),
                children: [
                  _sectionLabel('Sélection'),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Rôle',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.tertiaryLabel,
                                ),
                              ),
                              const SizedBox(height: 6),
                              DropdownButtonFormField<UserRole>(
                                value: _selectedRole,
                                decoration: InputDecoration(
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
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                ),
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: AppColors.label,
                                ),
                                items: _supportedRoles
                                    .map(
                                      (role) => DropdownMenuItem(
                                        value: role,
                                        child: Text(role.label),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (role) {
                                  if (role == null) return;
                                  setState(() {
                                    _selectedRole = role;
                                    _selectedUserId = null;
                                    _selectedPartenaireIds.clear();
                                    _selectedActifIds.clear();
                                  });
                                },
                              ),
                            ],
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(left: 16),
                          child: Divider(height: 0.5, thickness: 0.5),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Utilisateur',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.tertiaryLabel,
                                ),
                              ),
                              const SizedBox(height: 6),
                              DropdownButtonFormField<String>(
                                value: selectedUser?.id,
                                hint: const Text('Choisir un utilisateur'),
                                decoration: InputDecoration(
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
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                ),
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: AppColors.label,
                                ),
                                items: users
                                    .map(
                                      (u) => DropdownMenuItem(
                                        value: u.id,
                                        child: Text(u.displayName),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (userId) {
                                  if (userId == null) return;
                                  final user = users.where((u) => u.id == userId).firstOrNull;
                                  if (user == null) return;
                                  _hydrateFromUser(user);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (users.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, left: 4),
                      child: Text(
                        'Aucun utilisateur trouvé pour ce rôle.',
                        style: TextStyle(fontSize: 13, color: AppColors.quaternaryLabel),
                      ),
                    ),
                  const SizedBox(height: 24),
                  if (selectedUser == null)
                    const EmptyStateWidget(
                      icon: Icons.person_search_outlined,
                      title: 'Sélectionnez un utilisateur',
                      subtitle:
                          'Choisissez d\'abord un rôle et un profil à assigner.',
                    )
                  else ...[
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              image: selectedUser.photoUrl != null && selectedUser.photoUrl!.isNotEmpty
                                  ? DecorationImage(
                                      image: NetworkImage(selectedUser.photoUrl!),
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                            child: selectedUser.photoUrl == null || selectedUser.photoUrl!.isEmpty
                                ? Center(
                                    child: Text(
                                      selectedUser.displayName.isNotEmpty
                                          ? selectedUser.displayName[0].toUpperCase()
                                          : '?',
                                      style: const TextStyle(
                                        color: AppColors.primary,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  selectedUser.displayName,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing: -0.41,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  selectedUser.email,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.tertiaryLabel,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _selectedPartenaireIds.isEmpty
                                      ? 'Aucun partenaire sélectionné'
                                      : '${_selectedPartenaireIds.length} partenaire(s)',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: _selectedPartenaireIds.isEmpty
                                        ? AppColors.quaternaryLabel
                                        : AppColors.primary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    _sectionLabel('Partenaires'),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () => _selectAllActivePartenaires(partenaires),
                            child: const Text('Tous les actifs'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: _clearAllPartenaires,
                            child: const Text('Tout retirer'),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          ...partenaires.map((partenaire) {
                            final isChecked = _selectedPartenaireIds.contains(partenaire.id);
                            final isActive = _selectedActifIds.contains(partenaire.id);
                            return Column(
                              children: [
                                InkWell(
                                  onTap: () => _togglePartenaire(partenaire.id, !isChecked),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 30,
                                          height: 30,
                                          decoration: BoxDecoration(
                                            color: isChecked
                                                ? AppColors.primary.withValues(alpha: 0.12)
                                                : AppColors.secondaryFill,
                                            borderRadius: BorderRadius.circular(7),
                                          ),
                                          child: Icon(
                                            isChecked ? Icons.check_rounded : Icons.business_outlined,
                                            size: 17,
                                            color: isChecked ? AppColors.primary : AppColors.quaternaryLabel,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                partenaire.name,
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: isChecked ? FontWeight.w500 : FontWeight.w400,
                                                  letterSpacing: -0.41,
                                                  color: isChecked ? AppColors.label : AppColors.tertiaryLabel,
                                                ),
                                              ),
                                              if (isChecked && isActive)
                                                const Text(
                                                  'Partenaire actif',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: AppColors.success,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (isChecked)
                                          GestureDetector(
                                            onTap: () => _toggleActif(partenaire.id),
                                            child: Container(
                                              width: 22,
                                              height: 22,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: isActive ? AppColors.success : Colors.transparent,
                                                border: isActive
                                                    ? null
                                                    : Border.all(color: AppColors.tertiaryLabel, width: 1.5),
                                              ),
                                              child: isActive
                                                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                                                  : null,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (partenaire.id != partenaires.last.id)
                                  const Padding(
                                    padding: EdgeInsets.only(left: 56),
                                    child: Divider(height: 0.5, thickness: 0.5),
                                  ),
                              ],
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        'Décochez tous les partenaires pour retirer les assignations.',
                        style: TextStyle(fontSize: 13, color: AppColors.quaternaryLabel),
                      ),
                    ),
                  ],
                ],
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
          const Expanded(
            child: Text(
              'Assignations multi',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
            ),
          ),
          TextButton.icon(
            onPressed: _isSaving ? null : _saveAssignments,
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  void _hydrateFromUser(AppUser user) {
    final (ids, actifIds) = _resolveUserAssignments(user);
    setState(() {
      _selectedUserId = user.id;
      _selectedPartenaireIds
        ..clear()
        ..addAll(ids);
      _selectedActifIds
        ..clear()
        ..addAll(actifIds);
    });
  }

  void _seedFromUser(AppUser user) {
    final (ids, actifIds) = _resolveUserAssignments(user);
    _selectedUserId = user.id;
    _selectedPartenaireIds
      ..clear()
      ..addAll(ids);
    _selectedActifIds
      ..clear()
      ..addAll(actifIds);
  }

  (Set<String>, Set<String>) _resolveUserAssignments(AppUser user) {
    final ids = user.partenaireIds.toSet();
    final actifIds = user.partenaireActifIds.where(ids.contains).toSet();
    if (ids.isNotEmpty && actifIds.isEmpty) {
      actifIds.add(ids.first);
    }
    return (ids, actifIds);
  }

  void _togglePartenaire(String partenaireId, bool checked) {
    setState(() {
      if (checked) {
        _selectedPartenaireIds.add(partenaireId);
        _selectedActifIds.add(partenaireId);
      } else {
        _selectedPartenaireIds.remove(partenaireId);
        _selectedActifIds.remove(partenaireId);
      }
    });
  }

  void _toggleActif(String partenaireId) {
    setState(() {
      if (_selectedActifIds.contains(partenaireId)) {
        _selectedActifIds.remove(partenaireId);
      } else {
        _selectedActifIds.add(partenaireId);
      }
    });
  }

  void _selectAllActivePartenaires(List<Partenaire> partenairesActifs) {
    final allIds = partenairesActifs.map((p) => p.id).toSet();
    setState(() {
      _selectedPartenaireIds
        ..clear()
        ..addAll(allIds);
      _selectedActifIds
        ..clear()
        ..addAll(allIds);
    });
  }

  void _clearAllPartenaires() {
    setState(() {
      _selectedPartenaireIds.clear();
      _selectedActifIds.clear();
    });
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

  Future<void> _saveAssignments() async {
    final userId = _selectedUserId;
    if (userId == null) {
      showSnackBar(context, 'Sélectionnez un utilisateur', isError: true);
      return;
    }
    setState(() => _isSaving = true);
    try {
      await _userService.setPartenaireAssignments(
        userId: userId,
        role: _selectedRole,
        partenaireIds: _selectedPartenaireIds.toList(),
        partenaireActifIds: _selectedActifIds.toList(),
        adminId: context.read<AppState>().userId,
      );
      if (!mounted) return;
      showSnackBar(context, 'Assignations mises à jour');
    } catch (e) {
      if (!mounted) return;
      showSnackBar(context, 'Erreur: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}
