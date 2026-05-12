import 'package:flutter/material.dart';

import '../../models/produit_catalogue.dart';
import '../../models/stock_livreur.dart';
import '../../services/catalogue_service.dart';
import '../../services/livreur_stock_service.dart';
import '../../utils/helpers.dart';
import '../../config/app_constants.dart';
import '../../widgets/common_widgets.dart';

class LivreurStockTab extends StatefulWidget {
  const LivreurStockTab({
    super.key,
    required this.livreurId,
    required this.livreurNom,
    required this.partenaireId,
  });

  final String livreurId;
  final String livreurNom;
  final String partenaireId;

  @override
  State<LivreurStockTab> createState() => _LivreurStockTabState();
}

class _LivreurStockTabState extends State<LivreurStockTab> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<StockLivreur> _filterStocks(List<StockLivreur> stocks) {
    var result = stocks.where((s) => !s.isProduitDeleted).toList();
    if (_searchQuery.isEmpty) return result;
    return result.where((s) => s.produitNom.toLowerCase().contains(_searchQuery)).toList();
  }

  List<ProduitCatalogue> _filterProduits(List<ProduitCatalogue> produits) {
    if (_searchQuery.isEmpty) return produits;
    return produits.where((p) => p.nom.toLowerCase().contains(_searchQuery)).toList();
  }

  bool get _isWide => MediaQuery.of(context).size.width >= 900;

  Widget _buildSearchBar() {
    return Padding(
      padding: EdgeInsets.fromLTRB(_isWide ? 32 : 16, 12, _isWide ? 32 : 16, 4),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
          decoration: InputDecoration(
            hintText: 'Rechercher un produit...',
            hintStyle: const TextStyle(color: AppColors.quaternaryLabel, fontSize: 14),
            prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.quaternaryLabel),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 18, color: AppColors.quaternaryLabel),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            filled: true,
            fillColor: Colors.transparent,
          ),
          style: const TextStyle(fontSize: 14),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.partenaireId.isEmpty || widget.livreurId.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.inventory_2_outlined,
        title: 'Stock indisponible',
        subtitle: 'Aucun partenaire assigné.',
      );
    }

    final service = LivreurStockService();
    final catalogueService = CatalogueService();
    return Column(
      children: [
        _buildSearchBar(),
        Expanded(
          child: StreamBuilder<List<StockLivreur>>(
            stream: service.watchStockLivreurByPartenaire(
              livreurId: widget.livreurId,
              partenaireId: widget.partenaireId,
            ),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LoadingWidget();
              }
              final stocks = snapshot.data ?? [];
              if (stocks.isEmpty) {
                return StreamBuilder<List<ProduitCatalogue>>(
                  stream: catalogueService.getProduitsPartenaire(widget.partenaireId),
                  builder: (context, produitSnap) {
                    if (produitSnap.connectionState == ConnectionState.waiting) {
                      return const LoadingWidget();
                    }
                    final produits = _filterProduits(produitSnap.data ?? []);
                    if (produits.isEmpty && _searchQuery.isEmpty) {
                      return const EmptyStateWidget(
                        icon: Icons.warehouse_outlined,
                        title: 'Aucun stock attribué',
                        subtitle: 'Aucun produit disponible pour ce partenaire.',
                      );
                    }
                    return produits.isEmpty
                        ? const EmptyStateWidget(
                            icon: Icons.search_off,
                            title: 'Aucun résultat',
                            subtitle: 'Essayez un autre terme de recherche',
                          )
                        : ListView(
                            padding: EdgeInsets.symmetric(horizontal: _isWide ? 32 : 16, vertical: 4),
                            children: [
                              _sectionLabel('PRODUITS DISPONIBLES'),
                              const SizedBox(height: 8),
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Column(
                                  children: List.generate(produits.length, (i) {
                                    final produit = produits[i];
                                    final isLast = i == produits.length - 1;
                                    return Column(
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                          child: Row(
                                            children: [
                                              ProductThumbnail(
                                                photoUrl: produit.photoUrl,
                                                size: 44,
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      produit.nom,
                                                      maxLines: 2,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.41),
                                                    ),
                                                    const Text(
                                                      'Dispo: 0',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(fontSize: 12, color: AppColors.tertiaryLabel),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              TextButton(
                                                onPressed: () => _showDemandeDialogForProduct(
                                                  context,
                                                  produitId: produit.id,
                                                  produitNom: produit.nom,
                                                  stockActuel: 0,
                                                  partenaireIdOverride: produit.partenaireId,
                                                ),
                                                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                                                child: const Text('Demander', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (!isLast)
                                          const Padding(
                                            padding: EdgeInsets.only(left: 60),
                                            child: Divider(height: 0.5, thickness: 0.5),
                                          ),
                                      ],
                                    );
                                  }),
                                ),
                              ),
                            ],
                          );
                  },
                );
              }
              // Fetch catalogue to get photo URLs for stock items
              return StreamBuilder<List<ProduitCatalogue>>(
                stream: catalogueService.getProduitsPartenaire(widget.partenaireId),
                builder: (context, catSnap) {
                  final catalogueMap = <String, ProduitCatalogue>{};
                  if (catSnap.data != null) {
                    for (final p in catSnap.data!) {
                      catalogueMap[p.id] = p;
                    }
                  }
                  var filteredStocks = _filterStocks(stocks);
                  if (catalogueMap.isNotEmpty) {
                    filteredStocks = filteredStocks.where((s) => catalogueMap.containsKey(s.produitId)).toList();
                  }
                  return filteredStocks.isEmpty
                      ? const EmptyStateWidget(
                          icon: Icons.search_off,
                          title: 'Aucun résultat',
                          subtitle: 'Essayez un autre terme de recherche',
                        )
                      : ListView(
                          padding: EdgeInsets.symmetric(horizontal: _isWide ? 32 : 16, vertical: 4),
                          children: [
                            _sectionLabel('MON STOCK'),
                            const SizedBox(height: 8),
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: List.generate(filteredStocks.length, (i) {
                                  final stock = filteredStocks[i];
                                  final isLast = i == filteredStocks.length - 1;
                                  final isLow = stock.isLowStock;
                                  final photoUrl = catalogueMap[stock.produitId]?.photoUrl;
                                  return Column(
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                        child: Row(
                                          children: [
                                            ProductThumbnail(
                                              photoUrl: photoUrl,
                                              size: 44,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    stock.produitNom,
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, letterSpacing: -0.41),
                                                  ),
                                                  Text(
                                                    isLow
                                                        ? 'Stock: ${stock.quantite} (seuil ${stock.seuilAlerte})'
                                                        : 'Stock: ${stock.quantite}',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: isLow ? AppColors.warning : AppColors.tertiaryLabel,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: isLow
                                                    ? AppColors.warning.withValues(alpha: 0.1)
                                                    : AppColors.success.withValues(alpha: 0.1),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '${stock.quantite}',
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                  color: isLow ? AppColors.warning : AppColors.success,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            TextButton(
                                              onPressed: () => _showDemandeDialogForProduct(
                                                context,
                                                produitId: stock.produitId,
                                                produitNom: stock.produitNom,
                                                stockActuel: stock.quantite,
                                                partenaireIdOverride: stock.partenaireId,
                                              ),
                                              style: TextButton.styleFrom(foregroundColor: AppColors.primary),
                                              child: const Text('Demander', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (!isLast)
                                        const Padding(
                                          padding: EdgeInsets.only(left: 60),
                                          child: Divider(height: 0.5, thickness: 0.5),
                                        ),
                                    ],
                                  );
                                }),
                              ),
                            ),
                          ],
                        );
                },
              );
            },
          ),
        ),
      ],
    );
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

  void _showDemandeDialogForProduct(
    BuildContext context, {
    required String produitId,
    required String produitNom,
    required int stockActuel,
    required String partenaireIdOverride,
  }) {
    final qtyCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final service = LivreurStockService();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Réappro — $produitNom'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.secondaryFill,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Dispo: $stockActuel',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Quantité demandée',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: AppColors.secondaryFill,
                ),
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  if (n == null || n <= 0) return 'Quantité invalide';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: noteCtrl,
                decoration: InputDecoration(
                  labelText: 'Note (optionnel)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: AppColors.secondaryFill,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              await service.creerDemandeReappro(
                partenaireId: partenaireIdOverride,
                livreurId: widget.livreurId,
                livreurNom: widget.livreurNom,
                produitId: produitId,
                produitNom: produitNom,
                quantiteDemandee: int.parse(qtyCtrl.text.trim()),
                noteLivreur: noteCtrl.text.trim().isEmpty
                    ? null
                    : noteCtrl.text.trim(),
              );
              if (ctx.mounted) {
                Navigator.pop(ctx);
                showSnackBar(context, 'Demande envoyée au gestionnaire');
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
  }
}
