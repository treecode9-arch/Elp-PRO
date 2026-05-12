import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ── Design tokens (same as vitrine) ──────────────────────────────────────────

const _kInk = Color(0xFF0B1020);
const _kMuted = Color(0xFF64748B);
const _kLine = Color(0xFFE2E8F0);
const _kBg = Color(0xFFFBFCFF);
const _kSurface = Color(0xFFFFFFFF);
const _kSurfaceSoft = Color(0xFFF6F8FC);
const _kPrimary = Color(0xFF2457FF);
const _kMaxWidth = 1180.0;

// ── Legal Screen ─────────────────────────────────────────────────────────────

class LegalScreen extends StatefulWidget {
  final String initialTab;

  const LegalScreen({super.key, this.initialTab = 'privacy'});

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  late String _activeTab;

  static const _tabs = [
    _TabData(key: 'privacy', label: 'Politique de confidentialité'),
    _TabData(key: 'legal', label: 'Mentions légales'),
    _TabData(key: 'data-deletion', label: 'Suppression de compte'),
  ];

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 780;

    return Scaffold(
      backgroundColor: _kBg,
      body: SingleChildScrollView(
        child: Column(
          children: [
            // ── Header ──
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: wide ? 28 : 20,
                vertical: 28,
              ),
              color: _kInk,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _kMaxWidth),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.arrow_back_ios_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Retour',
                              style: GoogleFonts.inter(
                                fontSize: 14,
                                color: Colors.white.withOpacity(0.78),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      ..._tabs.map(
                        (tab) => Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: _TabChip(
                            label: tab.label,
                            active: _activeTab == tab.key,
                            onTap: () =>
                                setState(() => _activeTab = tab.key),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ── Content ──
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _kMaxWidth),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: wide ? 28 : 20,
                    vertical: wide ? 56 : 36,
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child: _buildTabContent(),
                  ),
                ),
              ),
            ),

            // ── Bottom bar ──
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 22),
              color: _kInk,
              child: Center(
                child: Text(
                  '© 2026 Express Logistics Pro. Tous droits réservés.',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: Colors.white.withOpacity(0.38),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    switch (_activeTab) {
      case 'legal':
        return const _LegalContent();
      case 'data-deletion':
        return const _DataDeletionContent();
      case 'privacy':
      default:
        return const _PrivacyContent();
    }
  }
}

// ── Tab chip ─────────────────────────────────────────────────────────────────

class _TabChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _TabChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: active ? Colors.white.withOpacity(0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? Colors.white.withOpacity(0.28)
                : Colors.white.withOpacity(0.08),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
            color: active ? Colors.white : Colors.white.withOpacity(0.52),
          ),
        ),
      ),
    );
  }
}

class _TabData {
  final String key;
  final String label;
  const _TabData({required this.key, required this.label});
}

// ── Section helpers ──────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 36, bottom: 12),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          color: _kInk,
          letterSpacing: -0.6,
        ),
      ),
    );
  }
}

class _Paragraph extends StatelessWidget {
  final String text;
  const _Paragraph(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 14.5,
          color: _kMuted,
          height: 1.78,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _BulletItem extends StatelessWidget {
  final String text;
  const _BulletItem(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 8),
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: _kPrimary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.inter(
                fontSize: 14,
                color: _kMuted,
                height: 1.68,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Privacy content ──────────────────────────────────────────────────────────

class _PrivacyContent extends StatelessWidget {
  const _PrivacyContent();

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('privacy'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Politique de confidentialité',
          style: GoogleFonts.inter(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            color: _kInk,
            letterSpacing: -1.8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Dernière mise à jour : 26 avril 2026',
          style: GoogleFonts.inter(
            fontSize: 13,
            color: _kMuted,
            fontWeight: FontWeight.w500,
          ),
        ),

        const _SectionTitle('1. Responsable du traitement'),
        const _Paragraph(
          'Le responsable du traitement des données personnelles est :\n\n'
          'Express Logistics Pro\n'
          'NINEA : 011735589 1C1\n'
          'RCCM : SN DKR 2024 A 49865\n'
          'Adresse : Dakar, Sénégal',
        ),

        const _SectionTitle('2. Données collectées'),
        const _Paragraph(
          'Nous collectons les données suivantes dans le cadre de l\'utilisation de notre plateforme :',
        ),
        const _BulletItem('Identité : nom, prénom, adresse email professionnelle'),
        const _BulletItem('Entreprise : raison sociale, secteur d\'activité'),
        const _BulletItem('Données de connexion : adresse IP, type de navigateur, logs de connexion'),
        const _BulletItem('Données opérationnelles : commandes, livraisons, zones couvertes'),
        const _BulletItem('Données de localisation : position GPS des livreurs (uniquement en cours de mission)'),

        const _SectionTitle('3. Finalités du traitement'),
        const _Paragraph(
          'Les données sont traitées pour les finalités suivantes :',
        ),
        const _BulletItem('Fourniture et amélioration des services de la plateforme'),
        const _BulletItem('Gestion des comptes utilisateurs et contrôle d\'accès par rôle'),
        const _BulletItem('Suivi opérationnel des livraisons en temps réel'),
        const _BulletItem('Réconciliation financière et rapports'),
        const _BulletItem('Envoi de notifications liées aux opérations'),
        const _BulletItem('Réponse aux demandes de contact via le formulaire'),

        const _SectionTitle('4. Base légale'),
        const _Paragraph(
          'Le traitement repose sur : l\'exécution du contrat de service, le consentement (notifications, cookies non essentiels), '
          'l\'intérêt légitime (sécurité, amélioration du service) et les obligations légales applicables au Sénégal '
          '(Loi n° 2008-25 relative au traitement des données à caractère personnel).',
        ),

        const _SectionTitle('5. Durée de conservation'),
        const _Paragraph(
          'Les données sont conservées pendant la durée du contrat et 5 ans après sa fin pour les données comptables et fiscales. '
          'Les logs de connexion sont conservés 1 an. Les données de localisation sont supprimées 30 jours après la fin de la mission du livreur.',
        ),

        const _SectionTitle('6. Partage des données'),
        const _Paragraph(
          'Les données ne sont jamais vendues. Elles peuvent être partagées avec :',
        ),
        const _BulletItem('Les partenaires commerciaux dans le cadre strict de la gestion des livraisons'),
        const _BulletItem('Les prestataires techniques hébergeant la plateforme (hébergement sécurisé, cloud)'),
        const _BulletItem('Les autorités compétentes sur requête légale'),

        const _SectionTitle('7. Sécurité'),
        const _Paragraph(
          'Nous mettons en œuvre des mesures techniques et organisationnelles appropriées : chiffrement des données en transit (TLS) '
          'et au repos, contrôle d\'accès par rôle, authentification sécurisée, surveillance continue, sauvegardes chiffrées.',
        ),

        const _SectionTitle('8. Vos droits'),
        const _Paragraph(
          'Conformément à la loi sénégalaise, vous disposez des droits suivants :',
        ),
        const _BulletItem('Droit d\'accès à vos données personnelles'),
        const _BulletItem('Droit de rectification des données inexactes'),
        const _BulletItem('Droit à l\'effacement (sous réserve des obligations légales)'),
        const _BulletItem('Droit à la limitation du traitement'),
        const _BulletItem('Droit à la portabilité de vos données'),
        const _BulletItem('Droit d\'opposition pour motif légitime'),
        const _Paragraph(
          'Pour exercer ces droits, contactez-nous via le formulaire de contact ou à l\'adresse email indiquée dans les mentions légales.',
        ),

        const _SectionTitle('9. Cookies'),
        const _Paragraph(
          'Nous utilisons des cookies essentiels au fonctionnement de la plateforme (session, authentification) '
          'et des cookies analytiques anonymisés pour améliorer l\'expérience utilisateur. Vous pouvez gérer vos préférences '
          'de cookies dans les paramètres de votre navigateur.',
        ),

        const _SectionTitle('10. Modifications'),
        const _Paragraph(
          'Cette politique peut être mise à jour. Toute modification substantielle sera notifiée via la plateforme. '
          'La date de dernière mise à jour est indiquée en tête de ce document.',
        ),
      ],
    );
  }
}

// ── Legal mentions content ───────────────────────────────────────────────────

class _LegalContent extends StatelessWidget {
  const _LegalContent();

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('legal'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Mentions légales',
          style: GoogleFonts.inter(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            color: _kInk,
            letterSpacing: -1.8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Dernière mise à jour : 26 avril 2026',
          style: GoogleFonts.inter(
            fontSize: 13,
            color: _kMuted,
            fontWeight: FontWeight.w500,
          ),
        ),

        const _SectionTitle('1. Éditeur du site'),
        _InfoCard(
          entries: [
            _InfoEntry(label: 'Raison sociale', value: 'Express Logistics Pro'),
            _InfoEntry(label: 'Représentant', value: 'Mr Younouss DIALLO'),
            _InfoEntry(label: 'Forme juridique', value: 'Société commerciale'),
            _InfoEntry(label: 'NINEA', value: '011735589 1C1'),
            _InfoEntry(label: 'RCCM', value: 'SN DKR 2024 A 49865'),
            _InfoEntry(label: 'Siège social', value: 'Dakar, Sénégal'),
          ],
        ),

        const _SectionTitle('2. Prestataire de développement'),
        _InfoCard(
          entries: [
            _InfoEntry(label: 'Raison sociale', value: 'TreeCode'),
            _InfoEntry(label: 'Représentant', value: 'Mr Parfait O. ASSOUME'),
            _InfoEntry(label: 'Qualité', value: 'Gérant'),
            _InfoEntry(label: 'NINEA', value: '0115003390 1A1'),
            _InfoEntry(label: 'RCCM', value: 'SN DKR 2024 A 36196'),
            _InfoEntry(label: 'Adresse', value: 'Liberté 6 Sicap Dakar, Sénégal'),
          ],
        ),

        const _SectionTitle('3. Hébergement'),
        const _Paragraph(
          'La plateforme est hébergée sur des infrastructures cloud sécurisées. '
          'Les serveurs sont situés dans des centres de données certifiés, conformes aux standards de sécurité et de disponibilité.',
        ),

        const _SectionTitle('4. Propriété intellectuelle'),
        const _Paragraph(
          'L\'ensemble des éléments composant la plateforme Express Logistics Pro (design, code, textes, logos, images, vidéos) '
          'sont la propriété exclusive d\'Express Logistics Pro ou de ses concédants de licence. '
          'Toute reproduction, représentation, modification ou diffusion, même partielle, est interdite sans autorisation écrite préalable.',
        ),

        const _SectionTitle('5. Conditions d\'utilisation'),
        const _Paragraph(
          'L\'utilisation de la plateforme est soumise aux conditions générales d\'utilisation et de vente applicables. '
          'L\'accès aux services nécessite la création d\'un compte et le respect des règles d\'utilisation définies par rôle '
          '(Partenaire, Closeuse, Livreur, Administrateur).',
        ),

        const _SectionTitle('6. Limitation de responsabilité'),
        const _Paragraph(
          'Express Logistics Pro s\'efforce de fournir des informations précises et à jour. Toutefois, elle ne saurait être tenue '
          'responsable des omissions, des inexactitudes ou des carences dans la mise à jour des informations. '
          'En aucun cas, Express Logistics Pro ne peut être tenu responsable des dommages directs ou indirects résultant '
          'de l\'accès ou de l\'utilisation de la plateforme.',
        ),

        const _SectionTitle('7. Droit applicable'),
        const _Paragraph(
          'Les présentes mentions légales sont régies par le droit sénégalais. En cas de litige, les tribunaux de Dakar '
          'seront seuls compétents.',
        ),

        const _SectionTitle('8. Contact'),
        const _Paragraph(
          'Pour toute question relative aux présentes mentions légales ou à la politique de confidentialité, '
          'vous pouvez nous contacter via le formulaire de contact disponible sur la plateforme.',
        ),
      ],
    );
  }
}

// ── Data deletion content ─────────────────────────────────────────────────────

class _DataDeletionContent extends StatelessWidget {
  const _DataDeletionContent();

  static const String _supportEmail = 'support@treecode.pro';

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('data-deletion'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Suppression du compte et des données',
          style: GoogleFonts.inter(
            fontSize: 36,
            fontWeight: FontWeight.w900,
            color: _kInk,
            letterSpacing: -1.8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Dernière mise à jour : 9 mai 2026',
          style: GoogleFonts.inter(
            fontSize: 13,
            color: _kMuted,
            fontWeight: FontWeight.w500,
          ),
        ),

        const _SectionTitle('1. Modèle de comptes'),
        const _Paragraph(
          'Express Logistics Pro est une application B2B fermée destinée aux équipes de logistique. '
          'Les comptes utilisateurs (administrateur, partenaire, livreur, closeuse, gestionnaire de stock, secrétaire) '
          'sont créés et gérés exclusivement par l\'administrateur de l\'organisation cliente. '
          'Aucune inscription publique n\'est possible.',
        ),

        const _SectionTitle('2. Comment demander la suppression de votre compte'),
        const _Paragraph(
          'Vous pouvez à tout moment demander la suppression de votre compte et des données personnelles '
          'qui vous sont associées. Deux voies sont possibles :',
        ),
        const _BulletItem(
          'Demande interne : contactez l\'administrateur de votre organisation, qui peut désactiver '
          'ou supprimer votre compte directement depuis l\'interface d\'administration.',
        ),
        const _BulletItem(
          'Demande directe à l\'éditeur : envoyez un e-mail à $_supportEmail '
          'depuis l\'adresse e-mail liée à votre compte, avec en objet « Suppression de compte ».',
        ),
        const _Paragraph(
          'Votre demande sera traitée dans un délai maximum de 30 jours ouvrés. '
          'Une confirmation vous sera envoyée par e-mail une fois la suppression effectuée.',
        ),

        const _SectionTitle('3. Données supprimées'),
        const _Paragraph(
          'Lors de la suppression, les données suivantes sont définitivement effacées de nos systèmes :',
        ),
        const _BulletItem('Votre profil (nom, prénom, e-mail, téléphone, photo, rôle)'),
        const _BulletItem('Vos identifiants d\'authentification (Firebase Auth)'),
        const _BulletItem('Vos jetons de notification push (FCM)'),
        const _BulletItem('Vos préférences personnelles enregistrées dans l\'application'),
        const _BulletItem('Vos notifications personnelles non lues'),

        const _SectionTitle('4. Données conservées (et pourquoi)'),
        const _Paragraph(
          'Pour des raisons légales, comptables et de continuité opérationnelle, certaines informations '
          'ne peuvent pas être supprimées immédiatement et sont anonymisées plutôt qu\'effacées :',
        ),
        const _BulletItem(
          'Données comptables et fiscales (commandes, paiements, règlements partenaires) : '
          'conservées 10 ans conformément aux obligations comptables.',
        ),
        const _BulletItem(
          'Journaux d\'activité (audit trail) liés à des opérations critiques : conservés 5 ans, '
          'avec votre identifiant remplacé par un identifiant anonyme.',
        ),
        const _BulletItem(
          'Logs de sécurité (connexions, tentatives suspectes) : conservés 1 an pour la lutte contre la fraude.',
        ),
        const _Paragraph(
          'Ces données conservées ne permettent plus de vous identifier directement après anonymisation.',
        ),

        const _SectionTitle('5. Contact pour exercer vos droits'),
        const _Paragraph(
          'Pour toute demande relative à la suppression de votre compte, à l\'accès à vos données, '
          'ou à l\'exercice de vos autres droits (rectification, opposition, portabilité), '
          'contactez-nous :',
        ),
        _InfoCard(
          entries: const [
            _InfoEntry(label: 'E-mail', value: _supportEmail),
            _InfoEntry(label: 'Objet', value: 'Suppression de compte'),
            _InfoEntry(label: 'Délai de traitement', value: '30 jours ouvrés maximum'),
            _InfoEntry(label: 'Responsable', value: 'Express Logistics Pro — Dakar, Sénégal'),
          ],
        ),
        const SizedBox(height: 8),
        const _Paragraph(
          'Conformément à la loi sénégalaise n° 2008-25 sur les données à caractère personnel, '
          'vous pouvez également saisir la Commission de Protection des Données Personnelles (CDP) en cas de litige.',
        ),
      ],
    );
  }
}

// ── Info card ─────────────────────────────────────────────────────────────────

class _InfoCard extends StatelessWidget {
  final List<_InfoEntry> entries;

  const _InfoCard({required this.entries});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _kSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _kLine),
        boxShadow: [
          BoxShadow(
            color: _kInk.withOpacity(0.04),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: entries
            .map((e) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 140,
                        child: Text(
                          e.label,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _kMuted,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          e.value,
                          style: GoogleFonts.inter(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _kInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ))
            .toList(),
      ),
    );
  }
}

class _InfoEntry {
  final String label;
  final String value;
  const _InfoEntry({required this.label, required this.value});
}
