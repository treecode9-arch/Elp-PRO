import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/firestore_parsers.dart';

enum DemandeReapproStatus {
  enAttente,
  validee,
  refusee,
  partielle;

  String get firestoreValue {
    switch (this) {
      case DemandeReapproStatus.enAttente:
        return 'en_attente';
      case DemandeReapproStatus.validee:
        return 'validee';
      case DemandeReapproStatus.refusee:
        return 'refusee';
      case DemandeReapproStatus.partielle:
        return 'partielle';
    }
  }

  String get label {
    switch (this) {
      case DemandeReapproStatus.enAttente:
        return 'En attente';
      case DemandeReapproStatus.validee:
        return 'Validée';
      case DemandeReapproStatus.refusee:
        return 'Refusée';
      case DemandeReapproStatus.partielle:
        return 'Partielle';
    }
  }

  static DemandeReapproStatus fromFirestore(String value) {
    return DemandeReapproStatus.values.firstWhere(
      (e) => e.firestoreValue == value,
      orElse: () => DemandeReapproStatus.enAttente,
    );
  }
}

class DemandeReappro {
  final String id;
  final String partenaireId;
  final String livreurId;
  final String livreurNom;
  final String produitId;
  final String produitNom;
  final int quantiteDemandee;
  final int quantiteServie;
  final DemandeReapproStatus status;
  final String? noteLivreur;
  final String? noteGestionnaire;
  final DateTime createdAt;
  final DateTime? processedAt;
  final String? processedBy;

  DemandeReappro({
    required this.id,
    required this.partenaireId,
    required this.livreurId,
    required this.livreurNom,
    required this.produitId,
    required this.produitNom,
    required this.quantiteDemandee,
    this.quantiteServie = 0,
    this.status = DemandeReapproStatus.enAttente,
    this.noteLivreur,
    this.noteGestionnaire,
    required this.createdAt,
    this.processedAt,
    this.processedBy,
  });

  factory DemandeReappro.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return DemandeReappro(
      id: doc.id,
      partenaireId: data['partenaireId'] ?? '',
      livreurId: data['livreurId'] ?? '',
      livreurNom: data['livreurNom'] ?? '',
      produitId: data['produitId'] ?? '',
      produitNom: data['produitNom'] ?? '',
      quantiteDemandee: parseFirestoreInt(data['quantiteDemandee']),
      quantiteServie: parseFirestoreInt(data['quantiteServie']),
      status: DemandeReapproStatus.fromFirestore(
        data['status'] ?? DemandeReapproStatus.enAttente.firestoreValue,
      ),
      noteLivreur: data['noteLivreur'],
      noteGestionnaire: data['noteGestionnaire'],
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      processedAt: (data['processedAt'] as Timestamp?)?.toDate(),
      processedBy: data['processedBy'],
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'partenaireId': partenaireId,
      'livreurId': livreurId,
      'livreurNom': livreurNom,
      'produitId': produitId,
      'produitNom': produitNom,
      'quantiteDemandee': quantiteDemandee,
      'quantiteServie': quantiteServie,
      'status': status.firestoreValue,
      'noteLivreur': noteLivreur,
      'noteGestionnaire': noteGestionnaire,
      'createdAt': Timestamp.fromDate(createdAt),
      'processedAt': processedAt != null ? Timestamp.fromDate(processedAt!) : null,
      'processedBy': processedBy,
    };
  }
}
