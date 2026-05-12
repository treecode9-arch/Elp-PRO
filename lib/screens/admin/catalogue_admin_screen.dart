import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../config/app_constants.dart';
import '../../models/partenaire.dart';
import '../../models/produit_catalogue.dart';
import '../../providers/app_state.dart';
import '../../services/catalogue_service.dart';
import '../../services/partenaire_service.dart';
import '../../services/stock_gestionnaire_service.dart';
import '../../services/user_service.dart';
import '../../models/stock_gestionnaire.dart';
import '../../models/user.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/product_image.dart';

// ══════════════════════════════════════════════════════════════════════════════
// Écran principal : sélection du partenaire puis liste des produits
// ══════════════════════════════════════════════════════════════════════════════

class CatalogueAdminScreen extends StatefulWidget {
  const CatalogueAdminScreen({super.key});

  @override
  State<CatalogueAdminScreen> createState() => _CatalogueAdminScreenState();
}

class _CatalogueAdminScreenState extends State<CatalogueAdminScreen> {
  final _partenaireService = PartenaireService();
  Partenaire? _selectedPartenaire;

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isWide ? null : AppBar(
        title: Text(
          _selectedPartenaire == null
              ? 'Catalogue'
              : _selectedPartenaire!.name,
        ),
        actions: [
          if (_selectedPartenaire != null)
            IconButton(
              icon: const Icon(Icons.swap_horiz),
              tooltip: 'Changer de partenaire',
              onPressed: () => setState(() => _selectedPartenaire = null),
            ),
        ],
      ),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(),
          Expanded(
            child: _selectedPartenaire == null
                ? _PartenaireSelector(
                    service: _partenaireService,
                    onSelected: (p) => setState(() => _selectedPartenaire = p),
                  )
                : _CataloguePartenaire(partenaire: _selectedPartenaire!),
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
          Expanded(
            child: Text(
              _selectedPartenaire == null ? 'Catalogue' : _selectedPartenaire!.name,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
            ),
          ),
          if (_selectedPartenaire != null)
            IconButton(
              icon: const Icon(Icons.swap_horiz),
              tooltip: 'Changer de partenaire',
              onPressed: () => setState(() => _selectedPartenaire = null),
            ),
        ],
      ),
    );
  }
}

// ── Sélecteur de partenaire ──────────────────────────────────────────────────

class _PartenaireSelector extends StatelessWidget {
  const _PartenaireSelector({required this.service, required this.onSelected});

  final PartenaireService service;
  final ValueChanged<Partenaire> onSelected;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Partenaire>>(
      stream: service.getActivePartenaires(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingWidget();
        }
        final partenaires = snapshot.data ?? [];
        if (partenaires.isEmpty) {
          return const EmptyStateWidget(
            icon: Icons.business_outlined,
            title: 'Aucun partenaire actif',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
          itemCount: partenaires.length,
          separatorBuilder: (context, i) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final p = partenaires[i];
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onSelected(p),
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
                        image: p.logoUrl != null
                            ? DecorationImage(
                                image: NetworkImage(p.logoUrl!),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      child: p.logoUrl == null
                          ? Center(
                              child: Text(
                                p.name[0].toUpperCase(),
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
                            p.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              letterSpacing: -0.41,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            p.email,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.tertiaryLabel,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: AppColors.quaternaryLabel, size: 20),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ── Liste des produits d'un partenaire ───────────────────────────────────────

class _CataloguePartenaire extends StatelessWidget {
  const _CataloguePartenaire({required this.partenaire});

  final Partenaire partenaire;

  @override
  Widget build(BuildContext context) {
    final service = CatalogueService();
    return StreamBuilder<List<ProduitCatalogue>>(
      stream: service.getTousProduits(partenaire.id),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingWidget();
        }
        final allProduits = snapshot.data ?? [];
        final pendingProduits = allProduits.where((p) => p.pendingApproval).toList();
        final normalProduits = allProduits.where((p) => !p.pendingApproval).toList();

        return Scaffold(
          backgroundColor: AppColors.background,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openForm(context, partenaire, null),
            icon: const Icon(Icons.add),
            label: const Text('Nouveau produit'),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          body: allProduits.isEmpty
              ? EmptyStateWidget(
                  icon: Icons.inventory_2_outlined,
                  title: 'Aucun produit dans le catalogue',
                  subtitle: 'Ajoutez le premier produit via le bouton +',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(32, 16, 32, 100),
                  children: [
                    // ── Pending approval section ──
                    if (pendingProduits.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.pending_actions, size: 20, color: AppColors.warning),
                            const SizedBox(width: 8),
                            Text(
                              '${pendingProduits.length} produit${pendingProduits.length > 1 ? 's' : ''} en attente de validation',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.warning,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...pendingProduits.map((p) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _PendingProduitCard(produit: p, partenaire: partenaire),
                      )),
                      const SizedBox(height: 16),
                    ],
                    // ── Normal products ──
                    ...normalProduits.map((p) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _ProduitCard(produit: p, partenaire: partenaire),
                    )),
                  ],
                ),
        );
      },
    );
  }

  void _openForm(
    BuildContext context,
    Partenaire partenaire,
    ProduitCatalogue? produit,
  ) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            _ProduitFormScreen(partenaire: partenaire, produit: produit),
      ),
    );
  }
}

// ── Card produit ─────────────────────────────────────────────────────────────

class _ProduitCard extends StatelessWidget {
  const _ProduitCard({required this.produit, required this.partenaire});

  final ProduitCatalogue produit;
  final Partenaire partenaire;

  Future<void> _deleteProduit(BuildContext context) async {
    final confirm = await showConfirmDialog(
      context,
      title: 'Supprimer ${produit.nom} ?',
      message:
          'Ce produit sera supprimé du catalogue.\nLe stock de ce produit chez tous les livreurs sera également supprimé.\nCette action est irréversible.',
    );
    if (confirm != true) return;

    try {
      final adminId = context.read<AppState>().userId;
      await CatalogueService().deleteProduit(
        produitId: produit.id,
        partenaireId: partenaire.id,
        adminId: adminId,
        produitNom: produit.nom,
      );
      if (context.mounted) {
        showSnackBar(context, '${produit.nom} supprimé');
      }
    } catch (e) {
      if (context.mounted) {
        showSnackBar(context, 'Erreur: $e', isError: true);
      }
    }
  }

  void _showAllocationDialog(BuildContext context, ProduitCatalogue produit, Partenaire partenaire) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => _AllocationSheet(
        produit: produit,
        partenaire: partenaire,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAlerte = produit.estEnRuptureAlerte;
    return Dismissible(
      key: ValueKey(produit.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _deleteProduit(context).then((_) => false),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.error,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 28),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                _ProduitFormScreen(partenaire: partenaire, produit: produit),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: isAlerte
                ? Border.all(color: AppColors.error.withValues(alpha: 0.3))
                : null,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ProductImage(
                  imageUrl: produit.photoUrl,
                  width: 56,
                  height: 56,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            produit.nom,
                            style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 16,
                              letterSpacing: -0.41,
                            ),
                          ),
                        ),
                        if (!produit.isActive)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.secondaryFill,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Inactif',
                              style: TextStyle(fontSize: 11, color: AppColors.tertiaryLabel),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      formatCurrency(produit.prix),
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.41,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(
                          Icons.inventory_2_outlined,
                          size: 14,
                          color: isAlerte ? AppColors.error : AppColors.quaternaryLabel,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${produit.stockDisponible} unités',
                          style: TextStyle(
                            fontSize: 13,
                            color: isAlerte
                                ? AppColors.error
                                : AppColors.tertiaryLabel,
                            fontWeight: isAlerte
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        if (isAlerte) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.warning_amber_rounded, size: 12, color: AppColors.error),
                                SizedBox(width: 2),
                                Text(
                                  'Alerte',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.error,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.people_outline, color: AppColors.primary.withValues(alpha: 0.7), size: 22),
                tooltip: 'Allouer aux gestionnaires',
                onPressed: () => _showAllocationDialog(context, produit, partenaire),
              ),
              IconButton(
                icon: Icon(Icons.delete_outline, color: AppColors.error.withValues(alpha: 0.7), size: 22),
                tooltip: 'Supprimer',
                onPressed: () => _deleteProduit(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Card produit en attente de validation ─────────────────────────────────────

class _PendingProduitCard extends StatelessWidget {
  const _PendingProduitCard({required this.produit, required this.partenaire});

  final ProduitCatalogue produit;
  final Partenaire partenaire;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ProductImage(
                  imageUrl: produit.photoUrl,
                  width: 56,
                  height: 56,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            produit.nom,
                            style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              fontSize: 16,
                              letterSpacing: -0.41,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.warning.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'En attente',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      formatCurrency(produit.prix),
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.41,
                      ),
                    ),
                    if (produit.description != null && produit.description!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        produit.description!,
                        style: const TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: OutlinedButton.icon(
                    onPressed: () => _rejectProduit(context),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Refuser', style: TextStyle(fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: BorderSide(color: AppColors.error.withValues(alpha: 0.5)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: ElevatedButton.icon(
                    onPressed: () => _approveProduit(context),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Approuver', style: TextStyle(fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _approveProduit(BuildContext context) async {
    final confirm = await showConfirmDialog(
      context,
      title: 'Approuver ${produit.nom} ?',
      message: 'Ce produit sera ajouté au catalogue actif du partenaire.',
    );
    if (confirm != true) return;

    try {
      final adminId = context.read<AppState>().userId;
      await CatalogueService().approveProduit(
        produitId: produit.id,
        adminId: adminId,
      );
      if (context.mounted) {
        showSnackBar(context, '${produit.nom} approuvé');
      }
    } catch (e) {
      if (context.mounted) {
        showSnackBar(context, 'Erreur: $e', isError: true);
      }
    }
  }

  Future<void> _rejectProduit(BuildContext context) async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Refuser ${produit.nom}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Indiquez la raison du refus :',
              style: TextStyle(fontSize: 14, color: AppColors.tertiaryLabel),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Ex: Photo non conforme, prix incorrect...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () {
              if (reasonCtrl.text.trim().isNotEmpty) {
                Navigator.pop(ctx, reasonCtrl.text.trim());
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Refuser', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (reason == null || reason.isEmpty) return;

    try {
      final adminId = context.read<AppState>().userId;
      await CatalogueService().rejectProduit(
        produitId: produit.id,
        adminId: adminId,
        reason: reason,
      );
      if (context.mounted) {
        showSnackBar(context, '${produit.nom} refusé');
      }
    } catch (e) {
      if (context.mounted) {
        showSnackBar(context, 'Erreur: $e', isError: true);
      }
    }
  }
}

class _PlaceholderPhoto extends StatelessWidget {
  // ignore: unused_element
  const _PlaceholderPhoto();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: AppColors.secondaryFill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        Icons.image_outlined,
        color: AppColors.quaternaryLabel,
        size: 24,
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// Formulaire création / édition d'un produit
// ══════════════════════════════════════════════════════════════════════════════

class _ProduitFormScreen extends StatefulWidget {
  const _ProduitFormScreen({required this.partenaire, this.produit});

  final Partenaire partenaire;
  final ProduitCatalogue? produit;

  @override
  State<_ProduitFormScreen> createState() => _ProduitFormScreenState();
}

class _ProduitFormScreenState extends State<_ProduitFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = CatalogueService();

  late final TextEditingController _nomCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _prixCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _seuilCtrl;

  bool _isActive = true;
  bool _isLoading = false;

  XFile? _pickedImage;
  Uint8List? _pickedBytes;
  String? _existingPhotoUrl;

  bool get _isEdit => widget.produit != null;
  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  void initState() {
    super.initState();
    final p = widget.produit;
    _nomCtrl = TextEditingController(text: p?.nom ?? '');
    _descCtrl = TextEditingController(text: p?.description ?? '');
    _prixCtrl = TextEditingController(
      text: p != null ? p.prix.toStringAsFixed(0) : '',
    );
    _stockCtrl = TextEditingController(
      text: p != null ? p.stockDisponible.toString() : '0',
    );
    _seuilCtrl = TextEditingController(
      text: p != null ? p.seuilAlerte.toString() : '5',
    );
    _isActive = p?.isActive ?? true;
    _existingPhotoUrl = p?.photoUrl;
  }

  @override
  void dispose() {
    _nomCtrl.dispose();
    _descCtrl.dispose();
    _prixCtrl.dispose();
    _stockCtrl.dispose();
    _seuilCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isWide ? null : AppBar(
        title: Text(_isEdit ? 'Modifier le produit' : 'Nouveau produit'),
        actions: _buildFormActions(),
      ),
      body: Column(
        children: [
          if (isWide) _buildDesktopHeader(),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 16, vertical: 20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Photo picker
                        Center(
                          child: GestureDetector(
                            onTap: _pickImage,
                            child: Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: _pickedBytes != null
                                      ? Image.memory(
                                          _pickedBytes!,
                                          width: 120,
                                          height: 120,
                                          fit: BoxFit.cover,
                                        )
                                      : _existingPhotoUrl != null
                                      ? ProductImage(
                                          imageUrl: _existingPhotoUrl,
                                          width: 120,
                                          height: 120,
                                        )
                                      : _EmptyPhotoBox(),
                                ),
                                Positioned(
                                  bottom: 4,
                                  right: 4,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),

                        _sectionLabel('Détails du produit'),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              _cleanField(
                                controller: _nomCtrl,
                                label: 'Nom du produit',
                                isRequired: true,
                                validator: (v) =>
                                    v == null || v.trim().isEmpty ? 'Nom requis' : null,
                              ),
                              const Padding(
                                padding: EdgeInsets.only(left: 16),
                                child: Divider(height: 0.5, thickness: 0.5),
                              ),
                              _cleanField(
                                controller: _descCtrl,
                                label: 'Description',
                                minLines: 2,
                                maxLines: 4,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        _sectionLabel('Tarification & Stock'),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              _cleanField(
                                controller: _prixCtrl,
                                label: 'Prix de vente (FCFA)',
                                isRequired: true,
                                keyboardType: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                validator: (v) {
                                  final n = double.tryParse(v ?? '');
                                  if (n == null || n <= 0) return 'Prix invalide';
                                  return null;
                                },
                              ),
                              const Padding(
                                padding: EdgeInsets.only(left: 16),
                                child: Divider(height: 0.5, thickness: 0.5),
                              ),
                              _cleanField(
                                controller: _stockCtrl,
                                label: 'Stock initial',
                                isRequired: true,
                                keyboardType: TextInputType.number,
                                validator: (v) {
                                  final n = int.tryParse(v ?? '');
                                  if (n == null || n < 0) return 'Invalide';
                                  return null;
                                },
                              ),
                              const Padding(
                                padding: EdgeInsets.only(left: 16),
                                child: Divider(height: 0.5, thickness: 0.5),
                              ),
                              _cleanField(
                                controller: _seuilCtrl,
                                label: 'Seuil d\'alerte',
                                isRequired: true,
                                keyboardType: TextInputType.number,
                                validator: (v) {
                                  final n = int.tryParse(v ?? '');
                                  if (n == null || n < 0) return 'Invalide';
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 32),

                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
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
                                : Text(
                                    _isEdit ? 'Enregistrer' : 'Créer le produit',
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: -0.41,
                                    ),
                                  ),
                          ),
                        ),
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

  List<Widget> _buildFormActions() {
    return [
      if (_isEdit)
        IconButton(
          icon: Icon(
            _isActive ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            color: _isActive ? AppColors.warning : AppColors.success,
          ),
          tooltip: _isActive ? 'Désactiver' : 'Activer',
          onPressed: _toggleActif,
        ),
      if (_isEdit)
        IconButton(
          icon: Icon(Icons.delete_outline, color: AppColors.error.withValues(alpha: 0.8)),
          tooltip: 'Supprimer',
          onPressed: _deleteProduit,
        ),
    ];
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
          Expanded(
            child: Text(
              _isEdit ? 'Modifier le produit' : 'Nouveau produit',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
            ),
          ),
          ..._buildFormActions(),
        ],
      ),
    );
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 80,
    );
    if (image != null) {
      final bytes = await image.readAsBytes();
      setState(() {
        _pickedImage = image;
        _pickedBytes = bytes;
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final adminId = context.read<AppState>().userId;
      final now = DateTime.now();

      if (_isEdit) {
        await _service.updateProduit(
          produitId: widget.produit!.id,
          data: {
            'nom': _nomCtrl.text.trim(),
            'description': _descCtrl.text.trim(),
            'prix': double.parse(_prixCtrl.text),
            'stockDisponible': int.parse(_stockCtrl.text),
            'seuilAlerte': int.parse(_seuilCtrl.text),
            'isActive': _isActive,
          },
          photoBytes: _pickedBytes,
          photoFileName: _pickedImage?.name,
          partenaireId: widget.partenaire.id,
        );
      } else {
        final produit = ProduitCatalogue(
          id: '',
          partenaireId: widget.partenaire.id,
          nom: _nomCtrl.text.trim(),
          description: _descCtrl.text.trim().isEmpty
              ? null
              : _descCtrl.text.trim(),
          prix: double.parse(_prixCtrl.text),
          stockDisponible: int.parse(_stockCtrl.text),
          seuilAlerte: int.parse(_seuilCtrl.text),
          isActive: true,
          createdAt: now,
          createdBy: adminId,
        );
        await _service.createProduit(
          produit: produit,
          photoBytes: _pickedBytes,
          photoFileName: _pickedImage?.name,
          adminId: adminId,
        );
      }

      if (mounted) {
        showSnackBar(
          context,
          _isEdit ? 'Produit mis à jour' : 'Produit créé avec succès',
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showSnackBar(context, 'Erreur: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleActif() async {
    final newVal = !_isActive;
    setState(() => _isActive = newVal);
    await _service.toggleActif(widget.produit!.id, newVal);
    if (mounted) {
      showSnackBar(context, newVal ? 'Produit activé' : 'Produit désactivé');
    }
  }

  Future<void> _deleteProduit() async {
    final confirm = await showConfirmDialog(
      context,
      title: 'Supprimer ${widget.produit!.nom} ?',
      message:
          'Ce produit sera supprimé du catalogue.\nLe stock de ce produit chez tous les livreurs sera également supprimé.\nCette action est irréversible.',
    );
    if (confirm != true) return;

    try {
      final adminId = context.read<AppState>().userId;
      await _service.deleteProduit(
        produitId: widget.produit!.id,
        partenaireId: widget.partenaire.id,
        adminId: adminId,
        produitNom: widget.produit!.nom,
      );
      if (mounted) {
        showSnackBar(context, '${widget.produit!.nom} supprimé');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        showSnackBar(context, 'Erreur: $e', isError: true);
      }
    }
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

  Widget _cleanField({
    required TextEditingController controller,
    required String label,
    bool isRequired = false,
    int minLines = 1,
    int maxLines = 1,
    TextInputType? keyboardType,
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
            minLines: minLines,
            maxLines: maxLines,
            keyboardType: keyboardType,
            validator: validator,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: AppColors.label,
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
                borderSide: const BorderSide(color: AppColors.error, width: 1.5),
              ),
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPhotoBox extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        color: AppColors.secondaryFill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.add_photo_alternate_outlined,
            size: 32,
            color: AppColors.quaternaryLabel,
          ),
          const SizedBox(height: 4),
          Text(
            'Ajouter photo',
            style: TextStyle(fontSize: 12, color: AppColors.quaternaryLabel),
          ),
        ],
      ),
    );
  }
}

// ── Allocation Sheet (admin alloue le stock aux gestionnaires) ────────────────

class _AllocationSheet extends StatefulWidget {
  const _AllocationSheet({required this.produit, required this.partenaire});

  final ProduitCatalogue produit;
  final Partenaire partenaire;

  @override
  State<_AllocationSheet> createState() => _AllocationSheetState();
}

class _AllocationSheetState extends State<_AllocationSheet> {
  final _service = StockGestionnaireService();
  final _userService = UserService();
  bool _isLoading = true;
  List<AppUser> _gestionnaires = [];
  List<StockGestionnaire> _allocations = [];
  final _controllers = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final ids = await _userService.getGestionnaireStockIdsByPartenaire(widget.partenaire.id);
      final List<AppUser> gestionnaires = [];
      for (final id in ids) {
        final user = await _userService.getUserById(id);
        if (user != null) gestionnaires.add(user);
      }
      final allocations = await _service.getAllocationsForProduit(widget.produit.id);

      if (mounted) {
        setState(() {
          _gestionnaires = gestionnaires;
          _allocations = allocations;
          _isLoading = false;
        });
        // Pre-fill controllers with existing allocations
        for (final alloc in allocations) {
          _controllers[alloc.gestionnaireId] ??= TextEditingController(
            text: '${alloc.quantiteAllouee}',
          );
        }
        // Create controllers for gestionnaires without allocations
        for (final g in gestionnaires) {
          _controllers[g.id] ??= TextEditingController();
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        showSnackBar(context, 'Erreur: $e', isError: true);
      }
    }
  }

  int get _totalAllocated {
    int total = 0;
    for (final c in _controllers.values) {
      final v = int.tryParse(c.text.trim()) ?? 0;
      total += v;
    }
    return total;
  }

  int get _remaining => widget.produit.stockDisponible - _totalAllocated;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.9,
      builder: (_, scrollCtrl) => Column(
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Allouer — ${widget.produit.nom}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _remaining < 0
                        ? AppColors.error.withValues(alpha: 0.1)
                        : AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Stock: ${widget.produit.stockDisponible} | Reste: $_remaining',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _remaining < 0 ? AppColors.error : AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          if (_isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_gestionnaires.isEmpty)
            const Expanded(
              child: Center(
                child: Text('Aucun gestionnaire de stock assigné à ce partenaire'),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _gestionnaires.length,
                itemBuilder: (_, i) {
                  final g = _gestionnaires[i];
                  final existing = _allocations.where((a) => a.gestionnaireId == g.id).firstOrNull;
                  final ctrl = _controllers[g.id]!;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.separator),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                            child: Text(
                              g.displayName[0].toUpperCase(),
                              style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(g.displayName, style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14)),
                                if (existing != null)
                                  Text(
                                    'Actuellement alloué: ${existing.quantiteAllouee} | Dispo: ${existing.quantiteDisponible}',
                                    style: const TextStyle(fontSize: 11, color: AppColors.tertiaryLabel),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 80,
                            child: TextFormField(
                              controller: ctrl,
                              decoration: InputDecoration(
                                labelText: 'Qté',
                                filled: true,
                                fillColor: AppColors.secondaryFill,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
                                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: AppColors.primary, width: 1.5)),
                              ),
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          if (!_isLoading && _gestionnaires.isNotEmpty)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _remaining < 0 ? null : _saveAllocations,
                    icon: const Icon(Icons.check),
                    label: const Text('Enregistrer les allocations'),
                    style: ElevatedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _saveAllocations() async {
    final adminId = context.read<AppState>().userId;
    try {
      for (final g in _gestionnaires) {
        final ctrl = _controllers[g.id]!;
        final quantite = int.tryParse(ctrl.text.trim()) ?? 0;
        if (quantite <= 0) continue;

        await _service.allocateStock(
          gestionnaireId: g.id,
          partenaireId: widget.partenaire.id,
          produitId: widget.produit.id,
          produitNom: widget.produit.nom,
          produitPhotoUrl: widget.produit.photoUrl ?? '',
          quantite: quantite,
          adminId: adminId,
        );
      }
      if (mounted) {
        showSnackBar(context, 'Allocations enregistrées');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        showSnackBar(context, 'Erreur: $e', isError: true);
      }
    }
  }
}
