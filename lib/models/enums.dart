enum UserRole {
  admin,
  partenaire,
  closeuse,
  livreur,
  gestionnaireStock,
  secretaire;

  String get label {
    switch (this) {
      case UserRole.admin:
        return 'Admin';
      case UserRole.partenaire:
        return 'Partenaire';
      case UserRole.closeuse:
        return 'Closeuse';
      case UserRole.livreur:
        return 'Livreur';
      case UserRole.gestionnaireStock:
        return 'Gestionnaire de stock';
      case UserRole.secretaire:
        return 'Secrétaire';
    }
  }
}

enum CommandeStatus {
  enAttente,
  priseEnCharge,
  enCours,
  enAttentePaiement,
  livree,
  tentativeEchouee,
  refusee,
  retournee,
  annulee;

  String get firestoreValue {
    switch (this) {
      case CommandeStatus.enAttente:
        return 'en_attente';
      case CommandeStatus.priseEnCharge:
        return 'prise_en_charge';
      case CommandeStatus.enCours:
        return 'en_cours';
      case CommandeStatus.enAttentePaiement:
        return 'en_attente_paiement';
      case CommandeStatus.livree:
        return 'livree';
      case CommandeStatus.tentativeEchouee:
        return 'tentative_echouee';
      case CommandeStatus.refusee:
        return 'refusee';
      case CommandeStatus.retournee:
        return 'retournee';
      case CommandeStatus.annulee:
        return 'annulee';
    }
  }

  String get label {
    switch (this) {
      case CommandeStatus.enAttente:
        return 'En attente';
      case CommandeStatus.priseEnCharge:
        return 'Prise en charge';
      case CommandeStatus.enCours:
        return 'En cours';
      case CommandeStatus.enAttentePaiement:
        return 'Attente paiement';
      case CommandeStatus.livree:
        return 'Livrée';
      case CommandeStatus.tentativeEchouee:
        return 'Tentative échouée';
      case CommandeStatus.refusee:
        return 'Refusée';
      case CommandeStatus.retournee:
        return 'Retournée';
      case CommandeStatus.annulee:
        return 'Annulée';
    }
  }

  static CommandeStatus fromFirestore(String value) {
    return CommandeStatus.values.firstWhere(
      (e) => e.firestoreValue == value,
      orElse: () => CommandeStatus.enAttente,
    );
  }
}

enum FailureReason {
  decrochePas,
  injoignable,
  clientIndisponible,
  reporte,
  refusClient,
  produitCasse,
  produitEndommage;

  String get firestoreValue {
    switch (this) {
      case FailureReason.decrochePas:
        return 'decroche_pas';
      case FailureReason.injoignable:
        return 'injoignable';
      case FailureReason.clientIndisponible:
        return 'client_indisponible';
      case FailureReason.reporte:
        return 'reporte';
      case FailureReason.refusClient:
        return 'refus_client';
      case FailureReason.produitCasse:
        return 'produit_casse';
      case FailureReason.produitEndommage:
        return 'produit_endommage';
    }
  }

  String get label {
    switch (this) {
      case FailureReason.decrochePas:
        return 'Décroche pas';
      case FailureReason.injoignable:
        return 'Injoignable';
      case FailureReason.clientIndisponible:
        return 'Client indisponible';
      case FailureReason.reporte:
        return 'Reporté';
      case FailureReason.refusClient:
        return 'Refus client';
      case FailureReason.produitCasse:
        return 'Produit cassé';
      case FailureReason.produitEndommage:
        return 'Produit endommagé';
    }
  }

  static FailureReason? fromFirestore(String? value) {
    if (value == null) return null;
    return FailureReason.values.firstWhere(
      (e) => e.firestoreValue == value,
      orElse: () => FailureReason.decrochePas,
    );
  }
}

enum WarehouseReturnDisposition {
  restockVendable,
  stockEndommage,
  stockQuarantaine;

  String get firestoreValue {
    switch (this) {
      case WarehouseReturnDisposition.restockVendable:
        return 'stock_disponible';
      case WarehouseReturnDisposition.stockEndommage:
        return 'stock_endommage';
      case WarehouseReturnDisposition.stockQuarantaine:
        return 'stock_quarantaine';
    }
  }

  String get label {
    switch (this) {
      case WarehouseReturnDisposition.restockVendable:
        return 'Retour vendable';
      case WarehouseReturnDisposition.stockEndommage:
        return 'Endommagé / non vendable';
      case WarehouseReturnDisposition.stockQuarantaine:
        return 'À contrôler (quarantaine)';
    }
  }

  String get inventoryField {
    switch (this) {
      case WarehouseReturnDisposition.restockVendable:
        return 'stockDisponible';
      case WarehouseReturnDisposition.stockEndommage:
        return 'stockEndommage';
      case WarehouseReturnDisposition.stockQuarantaine:
        return 'stockQuarantaine';
    }
  }

  static WarehouseReturnDisposition? fromFirestore(String? value) {
    if (value == null) return null;
    return WarehouseReturnDisposition.values.firstWhere(
      (e) => e.firestoreValue == value,
      orElse: () => WarehouseReturnDisposition.restockVendable,
    );
  }
}

enum PaymentStatus {
  nonApplicable,
  enAttente,
  payeEspeces,
  payeWave,
  remis;

  String get firestoreValue {
    switch (this) {
      case PaymentStatus.nonApplicable:
        return 'non_applicable';
      case PaymentStatus.enAttente:
        return 'en_attente';
      case PaymentStatus.payeEspeces:
        return 'paye_especes';
      case PaymentStatus.payeWave:
        return 'paye_wave';
      case PaymentStatus.remis:
        return 'remis';
    }
  }

  String get label {
    switch (this) {
      case PaymentStatus.nonApplicable:
        return 'Non applicable';
      case PaymentStatus.enAttente:
        return 'En attente de paiement';
      case PaymentStatus.payeEspeces:
        return 'Payé (espèces)';
      case PaymentStatus.payeWave:
        return 'Payé (Wave)';
      case PaymentStatus.remis:
        return 'Remis au partenaire';
    }
  }

  static PaymentStatus fromFirestore(String value) {
    return PaymentStatus.values.firstWhere(
      (e) => e.firestoreValue == value,
      orElse: () => PaymentStatus.nonApplicable,
    );
  }
}

enum ProductType {
  cosmetiques,
  vetements,
  electronique,
  alimentation,
  accessoires,
  autres;

  String get label {
    switch (this) {
      case ProductType.cosmetiques:
        return 'Cosmétiques';
      case ProductType.vetements:
        return 'Vêtements';
      case ProductType.electronique:
        return 'Électronique';
      case ProductType.alimentation:
        return 'Alimentation';
      case ProductType.accessoires:
        return 'Accessoires';
      case ProductType.autres:
        return 'Autres';
    }
  }

  static ProductType fromFirestore(String value) {
    return ProductType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ProductType.autres,
    );
  }
}

enum DeliveryFeeChargedTo {
  client,
  partenaire;

  String get firestoreValue {
    switch (this) {
      case DeliveryFeeChargedTo.client:
        return 'client';
      case DeliveryFeeChargedTo.partenaire:
        return 'partenaire';
    }
  }

  String get label {
    switch (this) {
      case DeliveryFeeChargedTo.client:
        return 'À la charge du client';
      case DeliveryFeeChargedTo.partenaire:
        return 'À la charge du partenaire';
    }
  }

  static DeliveryFeeChargedTo fromFirestore(String value) {
    return DeliveryFeeChargedTo.values.firstWhere(
      (e) => e.firestoreValue == value,
      orElse: () => DeliveryFeeChargedTo.client,
    );
  }
}

enum TypeMouvementStock {
  entree,
  sortie,
  retour,
  ajustement;

  String get firestoreValue {
    switch (this) {
      case TypeMouvementStock.entree:
        return 'entree';
      case TypeMouvementStock.sortie:
        return 'sortie';
      case TypeMouvementStock.retour:
        return 'retour';
      case TypeMouvementStock.ajustement:
        return 'ajustement';
    }
  }

  String get label {
    switch (this) {
      case TypeMouvementStock.entree:
        return 'Entrée en stock';
      case TypeMouvementStock.sortie:
        return 'Sortie (expédition)';
      case TypeMouvementStock.retour:
        return 'Retour livreur';
      case TypeMouvementStock.ajustement:
        return 'Ajustement inventaire';
    }
  }

  static TypeMouvementStock fromFirestore(String value) {
    return TypeMouvementStock.values.firstWhere(
      (e) => e.firestoreValue == value,
      orElse: () => TypeMouvementStock.ajustement,
    );
  }
}
