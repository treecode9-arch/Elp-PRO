import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/firestore_parsers.dart';

/// Stock allocation for a gestionnaire de stock.
/// Each gestionnaire sees only their allocated portion of a product.
class StockGestionnaire {
  final String id;
  final String gestionnaireId;
  final String partenaireId;
  final String produitId;
  final String produitNom;
  final String produitPhotoUrl;
  final int quantiteAllouee; // total allocated by admin
  final int quantiteSortie; // total units already distributed to livreurs
  final int seuilAlerte;
  final bool isProduitDeleted;
  final DateTime updatedAt;

  StockGestionnaire({
    required this.id,
    required this.gestionnaireId,
    required this.partenaireId,
    required this.produitId,
    required this.produitNom,
    this.produitPhotoUrl = '',
    required this.quantiteAllouee,
    this.quantiteSortie = 0,
    this.seuilAlerte = 5,
    this.isProduitDeleted = false,
    required this.updatedAt,
  });

  /// Remaining units the gestionnaire can distribute.
  int get quantiteDisponible {
    final disponible = quantiteAllouee - quantiteSortie;
    return disponible < 0 ? 0 : disponible;
  }

  bool get isLowStock => quantiteDisponible <= seuilAlerte;

  /// Composite document ID: {gestionnaireId}_{produitId}
  static String docId({required String gestionnaireId, required String produitId}) =>
      '${gestionnaireId}_$produitId';

  factory StockGestionnaire.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return StockGestionnaire(
      id: doc.id,
      gestionnaireId: data['gestionnaireId'] ?? '',
      partenaireId: data['partenaireId'] ?? '',
      produitId: data['produitId'] ?? '',
      produitNom: data['produitNom'] ?? '',
      produitPhotoUrl: data['produitPhotoUrl'] ?? '',
      quantiteAllouee: parseFirestoreInt(data['quantiteAllouee']),
      quantiteSortie: parseFirestoreInt(data['quantiteSortie']),
      seuilAlerte: parseFirestoreInt(data['seuilAlerte'], fallback: 5),
      isProduitDeleted: data['isProduitDeleted'] ?? false,
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'gestionnaireId': gestionnaireId,
      'partenaireId': partenaireId,
      'produitId': produitId,
      'produitNom': produitNom,
      'produitPhotoUrl': produitPhotoUrl,
      'quantiteAllouee': quantiteAllouee,
      'quantiteSortie': quantiteSortie,
      'seuilAlerte': seuilAlerte,
      'isProduitDeleted': isProduitDeleted,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }
}
