import 'package:cloud_firestore/cloud_firestore.dart';
import 'enums.dart';
import '../utils/firestore_parsers.dart';

class MouvementStock {
  final String id;
  final String partenaireId;
  final String produitId;
  final String produitNom;
  final TypeMouvementStock type;
  final int quantite;
  final String? commandeId;
  final String? note;
  final String userId;
  final DateTime createdAt;

  MouvementStock({
    required this.id,
    required this.partenaireId,
    required this.produitId,
    required this.produitNom,
    required this.type,
    required this.quantite,
    this.commandeId,
    this.note,
    required this.userId,
    required this.createdAt,
  });

  factory MouvementStock.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return MouvementStock(
      id: doc.id,
      partenaireId: data['partenaireId'] ?? '',
      produitId: data['produitId'] ?? '',
      produitNom: data['produitNom'] ?? '',
      type: TypeMouvementStock.fromFirestore(data['type'] ?? 'ajustement'),
      quantite: parseFirestoreInt(data['quantite']),
      commandeId: data['commandeId'],
      note: data['note'],
      userId: data['userId'] ?? '',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'partenaireId': partenaireId,
      'produitId': produitId,
      'produitNom': produitNom,
      'type': type.firestoreValue,
      'quantite': quantite,
      'commandeId': commandeId,
      'note': note,
      'userId': userId,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }
}
