import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/firestore_parsers.dart';

class StockLivreur {
  final String id;
  final String livreurId;
  final String partenaireId;
  final String produitId;
  final String produitNom;
  final int quantite;
  @Deprecated('Les quantités réservées ne sont plus utilisées. Toujours 0.')
  final int quantiteReservee;
  final int seuilAlerte;
  final bool isProduitDeleted;
  final String gestionnaireId;
  final DateTime updatedAt;

  StockLivreur({
    required this.id,
    required this.livreurId,
    required this.partenaireId,
    required this.produitId,
    required this.produitNom,
    required this.quantite,
    this.quantiteReservee = 0,
    this.seuilAlerte = 5,
    this.isProduitDeleted = false,
    this.gestionnaireId = '',
    required this.updatedAt,
  });

  /// Toujours égal à `quantite` désormais : les réservations sont supprimées.
  int get quantiteDisponible => quantite;

  bool get isLowStock => quantite <= seuilAlerte;

  factory StockLivreur.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return StockLivreur(
      id: doc.id,
      livreurId: data['livreurId'] ?? '',
      partenaireId: data['partenaireId'] ?? '',
      produitId: data['produitId'] ?? '',
      produitNom: data['produitNom'] ?? '',
      quantite: parseFirestoreInt(data['quantite']),
      quantiteReservee: parseFirestoreInt(data['quantiteReservee']),
      seuilAlerte: parseFirestoreInt(data['seuilAlerte'], fallback: 5),
      isProduitDeleted: data['isProduitDeleted'] ?? false,
      gestionnaireId: data['gestionnaireId'] ?? '',
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'livreurId': livreurId,
      'partenaireId': partenaireId,
      'produitId': produitId,
      'produitNom': produitNom,
      'quantite': quantite,
      'quantiteReservee': quantiteReservee,
      'seuilAlerte': seuilAlerte,
      'isProduitDeleted': isProduitDeleted,
      'gestionnaireId': gestionnaireId,
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }
}
