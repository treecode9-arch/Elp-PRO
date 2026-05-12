import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../config/app_constants.dart';
import '../../models/produit_catalogue.dart';
import '../../providers/app_state.dart';
import '../../services/catalogue_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/product_image.dart';

class PartenaireCatalogueScreen extends StatelessWidget {
  const PartenaireCatalogueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final partenaireId = context.watch<AppState>().partenaireId;
    final service = CatalogueService();
    final isWide = MediaQuery.of(context).size.width >= 900;

    if (partenaireId.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.business_outlined,
        title: 'Profil partenaire indisponible',
      );
    }

    return StreamBuilder<List<ProduitCatalogue>>(
      stream: service.getTousProduits(partenaireId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingWidget();
        }
        final allProduits = snapshot.data ?? [];
        final actifs = allProduits.where((p) => p.isActive && !p.pendingApproval).toList();
        final enAttente = allProduits.where((p) => p.pendingApproval).toList();
        final rejetes = allProduits.where((p) => !p.isActive && !p.pendingApproval && p.rejectionReason != null).toList();

        return Scaffold(
          backgroundColor: AppColors.background,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _PartenaireProduitFormScreen(partenaireId: partenaireId),
              ),
            ),
            icon: const Icon(Icons.add),
            label: const Text('Proposer un produit'),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(isWide ? 32 : 16, 16, isWide ? 32 : 16, 100),
            children: [
              // ── En attente de validation ──
              if (enAttente.isNotEmpty) ...[
                _sectionLabel('EN ATTENTE DE VALIDATION', AppColors.warning),
                const SizedBox(height: 8),
                ...enAttente.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _PartenaireProduitCard(produit: p, statusType: _StatusType.pending),
                )),
                const SizedBox(height: 20),
              ],

              // ── Refusés ──
              if (rejetes.isNotEmpty) ...[
                _sectionLabel('REFUSÉS', AppColors.error),
                const SizedBox(height: 8),
                ...rejetes.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _PartenaireProduitCard(produit: p, statusType: _StatusType.rejected),
                )),
                const SizedBox(height: 20),
              ],

              // ── Catalogue actif ──
              _sectionLabel('CATALOGUE ACTIF', AppColors.success),
              const SizedBox(height: 8),
              if (actifs.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Center(
                    child: Text(
                      'Aucun produit actif dans votre catalogue',
                      style: TextStyle(color: AppColors.tertiaryLabel, fontSize: 14),
                    ),
                  ),
                )
              else
                ...actifs.map((p) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _PartenaireProduitCard(produit: p, statusType: _StatusType.active),
                )),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionLabel(String text, Color color) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

// ── Types de status pour l'affichage ──────────────────────────────────────────

enum _StatusType { active, pending, rejected }

// ── Carte produit partenaire ─────────────────────────────────────────────────

class _PartenaireProduitCard extends StatelessWidget {
  const _PartenaireProduitCard({required this.produit, required this.statusType});

  final ProduitCatalogue produit;
  final _StatusType statusType;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: statusType == _StatusType.pending
            ? Border.all(color: AppColors.warning.withValues(alpha: 0.3))
            : statusType == _StatusType.rejected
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
                    _buildStatusBadge(),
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
                if (statusType == _StatusType.active) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 14,
                        color: produit.estEnRuptureAlerte
                            ? AppColors.error
                            : AppColors.quaternaryLabel,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${produit.stockDisponible} unités',
                        style: TextStyle(
                          fontSize: 13,
                          color: produit.estEnRuptureAlerte
                              ? AppColors.error
                              : AppColors.tertiaryLabel,
                          fontWeight: produit.estEnRuptureAlerte
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ],
                if (statusType == _StatusType.rejected && produit.rejectionReason != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, size: 14, color: AppColors.error),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            produit.rejectionReason!,
                            style: const TextStyle(fontSize: 12, color: AppColors.error),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge() {
    switch (statusType) {
      case _StatusType.active:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.success.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text(
            'Actif',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.success),
          ),
        );
      case _StatusType.pending:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text(
            'En attente',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.warning),
          ),
        );
      case _StatusType.rejected:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text(
            'Refusé',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.error),
          ),
        );
    }
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// Formulaire de proposition de produit par le partenaire
// ══════════════════════════════════════════════════════════════════════════════

class _PartenaireProduitFormScreen extends StatefulWidget {
  const _PartenaireProduitFormScreen({required this.partenaireId});

  final String partenaireId;

  @override
  State<_PartenaireProduitFormScreen> createState() => _PartenaireProduitFormScreenState();
}

class _PartenaireProduitFormScreenState extends State<_PartenaireProduitFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = CatalogueService();

  final _nomCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _prixCtrl = TextEditingController();

  bool _isLoading = false;
  XFile? _pickedImage;
  Uint8List? _pickedBytes;

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  @override
  void dispose() {
    _nomCtrl.dispose();
    _descCtrl.dispose();
    _prixCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = _isWide;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: isWide
          ? null
          : AppBar(title: const Text('Proposer un produit')),
      body: Column(
        children: [
          if (isWide)
            Container(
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
                  const Text(
                    'Proposer un produit',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.41),
                  ),
                ],
              ),
            ),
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
                        // Info banner
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.info_outline, size: 18, color: AppColors.primary),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Ce produit sera soumis à l\'approbation de l\'administrateur avant d\'apparaître dans le catalogue.',
                                  style: TextStyle(fontSize: 13, color: AppColors.primary, height: 1.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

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
                                      : Container(
                                          width: 120,
                                          height: 120,
                                          decoration: BoxDecoration(
                                            color: AppColors.secondaryFill,
                                            borderRadius: BorderRadius.circular(14),
                                          ),
                                          child: const Icon(
                                            Icons.add_photo_alternate_outlined,
                                            size: 36,
                                            color: AppColors.quaternaryLabel,
                                          ),
                                        ),
                                ),
                                Positioned(
                                  bottom: 4,
                                  right: 4,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      color: AppColors.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),

                        // Détails
                        _sectionLabel('DÉTAILS DU PRODUIT'),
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

                        // Prix
                        _sectionLabel('TARIFICATION'),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: _cleanField(
                            controller: _prixCtrl,
                            label: 'Prix de vente (FCFA)',
                            isRequired: true,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            validator: (v) {
                              final n = double.tryParse(v ?? '');
                              if (n == null || n <= 0) return 'Prix invalide';
                              return null;
                            },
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
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                            child: _isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Text(
                                    'Soumettre pour validation',
                                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.41),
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
      final userId = context.read<AppState>().userId;
      final now = DateTime.now();

      final produit = ProduitCatalogue(
        id: '',
        partenaireId: widget.partenaireId,
        nom: _nomCtrl.text.trim(),
        description: _descCtrl.text.trim().isEmpty ? null : _descCtrl.text.trim(),
        prix: double.parse(_prixCtrl.text),
        stockDisponible: 0,
        seuilAlerte: 5,
        isActive: false,
        pendingApproval: true,
        createdAt: now,
        createdBy: userId,
      );

      await _service.createProduitByPartenaire(
        produit: produit,
        photoBytes: _pickedBytes,
        photoFileName: _pickedImage?.name,
        partenaireId: userId,
      );

      if (mounted) {
        showSnackBar(context, 'Produit soumis pour validation');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showSnackBar(context, 'Erreur: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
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
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.tertiaryLabel),
              ),
              if (isRequired)
                Text(' *', style: TextStyle(fontSize: 13, color: AppColors.error)),
            ],
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            minLines: minLines,
            maxLines: maxLines,
            keyboardType: keyboardType,
            validator: validator,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: AppColors.label),
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.secondaryFill,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
              errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.error)),
              focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: AppColors.error, width: 1.5)),
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }
}
