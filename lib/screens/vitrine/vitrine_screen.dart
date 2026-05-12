import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../../config/env.dart';

// ── Design tokens ────────────────────────────────────────────────────────────

const _kInk = Color(0xFF0B1020);
const _kInkSoft = Color(0xFF334155);
const _kMuted = Color(0xFF64748B);
const _kLine = Color(0xFFE2E8F0);

const _kBg = Color(0xFFFBFCFF);
const _kSurface = Color(0xFFFFFFFF);
const _kSurfaceSoft = Color(0xFFF6F8FC);

const _kPrimary = Color(0xFF2457FF);
const _kPrimaryDark = Color(0xFF1639B5);
const _kCyan = Color(0xFF19C6FF);
const _kViolet = Color(0xFF8B5CF6);
const _kAmber = Color(0xFFFFB020);
const _kGreen = Color(0xFF10B981);
const _kOrange = Color(0xFFF97316);

const _kNavHeight = 82.0;
const _kMaxWidth = 1180.0;

// ── VitrineScreen ─────────────────────────────────────────────────────────────

class VitrineScreen extends StatefulWidget {
  const VitrineScreen({super.key});

  @override
  State<VitrineScreen> createState() => _VitrineScreenState();
}

class _VitrineScreenState extends State<VitrineScreen> {
  final _scrollController = ScrollController();

  final _heroKey = GlobalKey();
  final _howKey = GlobalKey();
  final _aboutKey = GlobalKey();
  final _downloadKey = GlobalKey();
  final _contactKey = GlobalKey();

  bool _scrolled = false;

  @override
  void initState() {
    super.initState();

    _scrollController.addListener(() {
      final isScrolled = _scrollController.offset > 18;
      if (isScrolled != _scrolled) {
        setState(() => _scrolled = isScrolled);
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;

    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 760),
      curve: Curves.easeInOutCubic,
    );
  }

  void _onNav(String section) {
    switch (section) {
      case 'hero':
        _scrollTo(_heroKey);
        break;
      case 'how':
        _scrollTo(_howKey);
        break;
      case 'about':
        _scrollTo(_aboutKey);
        break;
      case 'contact':
        _scrollTo(_contactKey);
        break;
      case 'download':
        _scrollTo(_downloadKey);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _AtmospherePainter(),
            ),
          ),
          SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: _kNavHeight + 10),
                _HeroSection(
                  key: _heroKey,
                  onDiscover: () => _scrollTo(_aboutKey),
                  onLogin: () => Navigator.pushNamed(context, '/login'),
                ),
                const _StatsBar(),
                _AboutSection(key: _aboutKey),
                _HowItWorksSection(key: _howKey),
                _DownloadSection(key: _downloadKey),
                _CtaSection(
                  key: _contactKey,
                  onLogin: () => Navigator.pushNamed(context, '/login'),
                ),
                const _Footer(),
              ],
            ),
          ),
          Positioned(
            top: 18,
            left: 0,
            right: 0,
            child: _NavBar(
              scrolled: _scrolled,
              onNav: _onNav,
              onLogin: () => Navigator.pushNamed(context, '/login'),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Background painter ────────────────────────────────────────────────────────

class _AtmospherePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 80);

    paint.color = _kPrimary.withOpacity(0.12);
    canvas.drawCircle(Offset(size.width * 0.14, size.height * 0.08), 180, paint);

    paint.color = _kCyan.withOpacity(0.10);
    canvas.drawCircle(Offset(size.width * 0.92, size.height * 0.18), 210, paint);

    paint.color = _kViolet.withOpacity(0.08);
    canvas.drawCircle(Offset(size.width * 0.78, size.height * 0.48), 260, paint);

    paint.color = _kAmber.withOpacity(0.08);
    canvas.drawCircle(Offset(size.width * 0.12, size.height * 0.60), 220, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── NavBar ────────────────────────────────────────────────────────────────────

class _NavBar extends StatelessWidget {
  final bool scrolled;
  final void Function(String) onNav;
  final VoidCallback onLogin;

  const _NavBar({
    required this.scrolled,
    required this.onNav,
    required this.onLogin,
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kMaxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                height: 58,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(scrolled ? 0.82 : 0.68),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.75),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _kInk.withOpacity(scrolled ? 0.10 : 0.06),
                      blurRadius: scrolled ? 28 : 18,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    _Logo(onTap: () => onNav('hero')),
                    const Spacer(),
                    if (wide) ...[
                      _NavLink('À propos', () => onNav('about')),
                      _NavLink('Process', () => onNav('how')),
                      _NavLink('Application', () => onNav('download')),
                      _NavLink('Contact', () => onNav('contact')),
                      const SizedBox(width: 8),
                      _GhostButton(
                        label: 'Se connecter',
                        onPressed: onLogin,
                      ),
                    ] else ...[
                      IconButton(
                        onPressed: () => _showMobileMenu(context),
                        icon: const Icon(Icons.menu_rounded, color: _kInk),
                        tooltip: 'Menu',
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showMobileMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return Container(
          margin: const EdgeInsets.all(14),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: _kInk.withOpacity(0.16),
                blurRadius: 34,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MobileItem(
                  icon: Icons.info_outline_rounded,
                  label: 'À propos',
                  onTap: () {
                    Navigator.pop(context);
                    onNav('about');
                  },
                ),
                _MobileItem(
                  icon: Icons.route_rounded,
                  label: 'Comment ça marche',
                  onTap: () {
                    Navigator.pop(context);
                    onNav('how');
                  },
                ),
                _MobileItem(
                  icon: Icons.android_rounded,
                  label: 'Télécharger l\'app',
                  onTap: () {
                    Navigator.pop(context);
                    onNav('download');
                  },
                ),
                _MobileItem(
                  icon: Icons.mail_outline_rounded,
                  label: 'Contact',
                  onTap: () {
                    Navigator.pop(context);
                    onNav('contact');
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: _PrimaryButton(
                    label: 'Se connecter',
                    onPressed: () {
                      Navigator.pop(context);
                      onLogin();
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Logo extends StatelessWidget {
  final VoidCallback onTap;

  const _Logo({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(left: 4, right: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
           
            const SizedBox(width: 10),
            Text(
              'Express',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _kInk,
                letterSpacing: -0.5,
              ),
            ),
            Text(
              ' Logistics',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: _kMuted,
                letterSpacing: -0.5,
              ),
            ),
            Text(
              ' Pro',
              style: GoogleFonts.inter(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: _kInk,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _NavLink(this.label, this.onTap);

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: _kInkSoft,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _MobileItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MobileItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: _kSurfaceSoft,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: _kPrimary, size: 20),
      ),
      title: Text(
        label,
        style: GoogleFonts.inter(
          fontWeight: FontWeight.w700,
          color: _kInk,
        ),
      ),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
    );
  }
}

// ── Buttons ──────────────────────────────────────────────────────────────────

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;

  const _PrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final child = icon == null
        ? Text(label)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 9),
              Text(label),
            ],
          );

    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: _kInk,
        foregroundColor: Colors.white,
        elevation: 0,
        shadowColor: Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 17),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        textStyle: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
      ),
      child: child,
    );
  }
}

class _GhostButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final bool light;

  const _GhostButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.light = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = light ? Colors.white : _kInk;

    final child = icon == null
        ? Text(label)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 9),
              Text(label),
            ],
          );

    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(
          color: light ? Colors.white.withOpacity(0.34) : _kLine,
          width: 1.2,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        textStyle: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
      ),
      child: child,
    );
  }
}

// ── Section helpers ──────────────────────────────────────────────────────────

class _SectionWrapper extends StatelessWidget {
  final Widget child;
  final Color? color;
  final double verticalPadding;

  const _SectionWrapper({
    required this.child,
    this.color,
    this.verticalPadding = 104,
  });

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 700;

    return Container(
      width: double.infinity,
      color: color,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kMaxWidth),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 20 : 28,
              vertical: compact ? verticalPadding * 0.68 : verticalPadding,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String subtitle;
  final bool alignLeft;

  const _SectionHeader({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.alignLeft = false,
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 768;

    return Column(
      crossAxisAlignment:
          alignLeft ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        _SectionTag(eyebrow),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: alignLeft ? 620 : 760),
          child: Text(
            title,
            textAlign: alignLeft ? TextAlign.left : TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: wide ? 48 : 32,
              fontWeight: FontWeight.w900,
              color: _kInk,
              letterSpacing: wide ? -2.1 : -1.25,
              height: 1.05,
            ),
          ),
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: alignLeft ? 560 : 620),
          child: Text(
            subtitle,
            textAlign: alignLeft ? TextAlign.left : TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: wide ? 16 : 14.5,
              color: _kMuted,
              height: 1.75,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionTag extends StatelessWidget {
  final String label;

  const _SectionTag(this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.78),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _kLine),
        boxShadow: [
          BoxShadow(
            color: _kInk.withOpacity(0.04),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Text(
        label.toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w900,
          color: _kPrimary,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

// ── Hero Section ─────────────────────────────────────────────────────────────

class _HeroSection extends StatelessWidget {
  final VoidCallback onDiscover;
  final VoidCallback onLogin;

  const _HeroSection({
    super.key,
    required this.onDiscover,
    required this.onLogin,
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 920;
    final compact = MediaQuery.of(context).size.width < 600;

    return Stack(
      children: [
        // ── GIF background ──
        Positioned.fill(
          child: FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.antiAlias,
            child: Image.asset(
              'lib/assets/video/Accuwise.gif',
              gaplessPlayback: true,
            ),
          ),
        ),

        // ── Dark overlay for readability ──
        Positioned.fill(
          child: Container(
            color: _kBg.withOpacity(compact ? 0.85 : 0.72),
          ),
        ),

        // ── Content ──
        _SectionWrapper(
          verticalPadding: wide ? 104 : (compact ? 24 : 66),
          child: wide
              ? Row(
                  children: [
                    Expanded(
                      flex: 11,
                      child: _HeroCopy(
                        onDiscover: onDiscover,
                        onLogin: onLogin,
                        alignLeft: true,
                      ),
                    ),
                    const SizedBox(width: 54),
                    const Expanded(
                      flex: 10,
                      child: _DashboardArtwork(),
                    ),
                  ],
                )
              : Column(
                  children: [
                    _HeroCopy(
                      onDiscover: onDiscover,
                      onLogin: onLogin,
                      alignLeft: compact ? true : false,
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 44),
                      const _DashboardArtwork(),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _HeroCopy extends StatelessWidget {
  final VoidCallback onDiscover;
  final VoidCallback onLogin;
  final bool alignLeft;

  const _HeroCopy({
    required this.onDiscover,
    required this.onLogin,
    required this.alignLeft,
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 920;
    final compact = MediaQuery.of(context).size.width < 600;

    return Column(
      crossAxisAlignment:
          alignLeft ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        const _SectionTag(' logistique nouvelle génération'),
        SizedBox(height: compact ? 14 : 26),
        Text(
          'Pilotez vos livraisons\navec une élégance\nopérationnelle.',
          textAlign: alignLeft ? TextAlign.left : TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: wide ? 68 : (compact ? 32 : 42),
            fontWeight: FontWeight.w900,
            color: _kInk,
            letterSpacing: wide ? -3.4 : (compact ? -1.3 : -1.8),
            height: 0.98,
          ),
        ),
        SizedBox(height: compact ? 12 : 24),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: compact ? double.infinity : 570),
          child: Text(
            'Express Logistics Pro réunit commandes, équipes, zones, livreurs, notifications et reporting dans une expérience fluide, claire et parfaitement maîtrisée.',
            textAlign: alignLeft ? TextAlign.left : TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: wide ? 17 : (compact ? 14 : 15),
              color: _kMuted,
              height: 1.78,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        SizedBox(height: compact ? 18 : 34),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: alignLeft ? WrapAlignment.start : WrapAlignment.center,
          children: [
            _PrimaryButton(
              label: compact ? 'Découvrir' : 'Découvrir la plateforme',
              icon: Icons.arrow_forward_rounded,
              onPressed: onDiscover,
            ),
            _GhostButton(
              label: 'Se connecter',
              icon: Icons.login_rounded,
              onPressed: onLogin,
            ),
          ],
        ),
        SizedBox(height: compact ? 16 : 34),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: alignLeft ? WrapAlignment.start : WrapAlignment.center,
          children: const [
            _TrustPill(icon: Icons.bolt_rounded, label: 'Temps réel'),
            _TrustPill(icon: Icons.map_rounded, label: 'Multi-zones'),
            _TrustPill(icon: Icons.verified_rounded, label: 'Accès sécurisés'),
          ],
        ),
      ],
    );
  }
}

class _TrustPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _TrustPill({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.72),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _kLine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: _kPrimary),
          const SizedBox(width: 7),
          Text(
            label,
            style: GoogleFonts.inter(
              color: _kInkSoft,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardArtwork extends StatelessWidget {
  const _DashboardArtwork();

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.02,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 28,
            right: 28,
            top: 28,
            bottom: 28,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _kPrimary.withOpacity(0.18),
                    _kCyan.withOpacity(0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 14,
            right: 18,
            child: _FloatingBadge(
              icon: Icons.notifications_active_rounded,
              label: '42 updates',
              color: _kOrange,
            ),
          ),
          Positioned(
            left: 0,
            bottom: 54,
            child: _FloatingBadge(
              icon: Icons.done_all_rounded,
              label: '98% livrées',
              color: _kGreen,
            ),
          ),
          Center(
            child: Transform.rotate(
              angle: -0.035,
              child: _GlassPanel(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _MiniDot(color: _kOrange),
                          const SizedBox(width: 7),
                          _MiniDot(color: _kAmber),
                          const SizedBox(width: 7),
                          _MiniDot(color: _kGreen),
                          const Spacer(),
                          Container(
                            width: 112,
                            height: 10,
                            decoration: BoxDecoration(
                              color: _kLine,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: _MetricTile(
                              label: 'Commandes',
                              value: '1 284',
                              color: _kPrimary,
                              icon: Icons.inventory_2_rounded,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _MetricTile(
                              label: 'En route',
                              value: '312',
                              color: _kCyan,
                              icon: Icons.delivery_dining_rounded,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              flex: 10,
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.72),
                                  borderRadius: BorderRadius.circular(26),
                                  border: Border.all(color: Colors.white),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Flux livraison',
                                      style: GoogleFonts.inter(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w900,
                                        color: _kInk,
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    const _RouteLine(
                                      title: 'Confirmée',
                                      subtitle: 'Closeuse',
                                      color: _kViolet,
                                    ),
                                    const _RouteLine(
                                      title: 'Prise en charge',
                                      subtitle: 'Livreur',
                                      color: _kPrimary,
                                    ),
                                    const _RouteLine(
                                      title: 'Livrée',
                                      subtitle: 'Client',
                                      color: _kGreen,
                                      last: true,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 8,
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: _kInk,
                                  borderRadius: BorderRadius.circular(26),
                                  boxShadow: [
                                    BoxShadow(
                                      color: _kInk.withOpacity(0.25),
                                      blurRadius: 28,
                                      offset: const Offset(0, 16),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      Icons.near_me_rounded,
                                      color: Colors.white.withOpacity(0.9),
                                      size: 22,
                                    ),
                                    const Spacer(),
                                    Text(
                                      'Zones actives',
                                      style: GoogleFonts.inter(
                                        color: Colors.white60,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '8 zones',
                                      style: GoogleFonts.inter(
                                        color: Colors.white,
                                        fontSize: 27,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -1.2,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        minHeight: 8,
                                        value: 0.74,
                                        backgroundColor:
                                            Colors.white.withOpacity(0.12),
                                        color: _kCyan,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassPanel extends StatelessWidget {
  final Widget child;

  const _GlassPanel({required this.child});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(38),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.66),
            borderRadius: BorderRadius.circular(38),
            border: Border.all(color: Colors.white.withOpacity(0.9), width: 1.3),
            boxShadow: [
              BoxShadow(
                color: _kPrimary.withOpacity(0.10),
                blurRadius: 44,
                offset: const Offset(0, 24),
              ),
              BoxShadow(
                color: _kInk.withOpacity(0.08),
                blurRadius: 26,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _FloatingBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _FloatingBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.90),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white),
        boxShadow: [
          BoxShadow(
            color: _kInk.withOpacity(0.10),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: _kInk,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniDot extends StatelessWidget {
  final Color color;

  const _MiniDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.76),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 16),
          Text(
            label,
            style: GoogleFonts.inter(
              color: _kMuted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: GoogleFonts.inter(
              color: _kInk,
              fontSize: 25,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.1,
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteLine extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color color;
  final bool last;

  const _RouteLine({
    required this.title,
    required this.subtitle,
    required this.color,
    this.last = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: _kLine,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Transform.translate(
              offset: const Offset(0, -4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      color: _kInk,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: GoogleFonts.inter(
                      color: _kMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Stats Bar ─────────────────────────────────────────────────────────────────

class _StatsBar extends StatelessWidget {
  const _StatsBar();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 720;
    final compact = MediaQuery.of(context).size.width < 600;

    final items = const [
      _StatItem(value: '3', label: 'Interfaces dédiées'),
      _StatItem(value: 'Live', label: 'Suivi instantané'),
      _StatItem(value: '360°', label: 'Vue opérationnelle'),
      _StatItem(value: 'Multi', label: 'Partenaires & zones'),
    ];

    return _SectionWrapper(
      verticalPadding: compact ? 16 : 28,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 12,
          vertical: compact ? 14 : 18,
        ),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.72),
          borderRadius: BorderRadius.circular(compact ? 24 : 32),
          border: Border.all(color: Colors.white),
          boxShadow: [
            BoxShadow(
              color: _kInk.withOpacity(0.05),
              blurRadius: 24,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: wide
            ? Row(
                children: items
                    .map((item) => Expanded(child: item))
                    .toList(),
              )
            : GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                childAspectRatio: compact ? 1.8 : 2.2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: items.toList(),
              ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String value;
  final String label;

  const _StatItem({
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 600;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: compact ? 24 : 30,
            fontWeight: FontWeight.w900,
            color: _kInk,
            letterSpacing: -1.4,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: compact ? 11 : 12.5,
            fontWeight: FontWeight.w700,
            color: _kMuted,
          ),
        ),
      ],
    );
  }
}

// ── About Section ────────────────────────────────────────────────────────────

class _AboutSection extends StatelessWidget {
  const _AboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 860;
    final compact = MediaQuery.of(context).size.width < 600;

    return _SectionWrapper(
      color: _kSurfaceSoft.withOpacity(0.72),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  flex: 11,
                  child: _AboutCopy(),
                ),
                const SizedBox(width: 44),
                const Expanded(
                  flex: 10,
                  child: _AboutVisual(),
                ),
              ],
            )
          : Column(
              children: [
                const _AboutCopy(),
                if (!compact) ...[
                  const SizedBox(height: 36),
                  const _AboutVisual(),
                ],
              ],
            ),
    );
  }
}

class _AboutCopy extends StatelessWidget {
  const _AboutCopy();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 860;
    final compact = MediaQuery.of(context).size.width < 600;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTag('À propos'),
        SizedBox(height: compact ? 18 : 26),
        Text(
          'La logistique,\nrendue simple\net élégante.',
          style: GoogleFonts.inter(
            fontSize: wide ? 48 : (compact ? 28 : 32),
            fontWeight: FontWeight.w900,
            color: _kInk,
            letterSpacing: wide ? -2.1 : (compact ? -1.1 : -1.25),
            height: 1.05,
          ),
        ),
        SizedBox(height: compact ? 14 : 20),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            'Express Logistics Pro est une plateforme  née de la conviction que la logistique peut être plus intelligente, plus fluide et plus humaine. Nous concevons des outils qui simplifient les opérations quotidiennes des équipes de livraison.',
            style: GoogleFonts.inter(
              fontSize: wide ? 16 : 14.5,
              color: _kMuted,
              height: 1.78,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            'Notre mission : offrir une visibilité totale sur chaque livraison, réduire les frictions opérationnelles et permettre à chaque acteur de la chaîne de travailler avec précision et confiance.',
            style: GoogleFonts.inter(
              fontSize: wide ? 16 : 14.5,
              color: _kMuted,
              height: 1.78,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 28),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: const [
            _TrustPill(icon: Icons.security_rounded, label: 'Données sécurisées'),
            _TrustPill(icon: Icons.cloud_rounded, label: 'Cloud natif'),
            _TrustPill(icon: Icons.speed_rounded, label: 'Déploiement rapide'),
          ],
        ),
      ],
    );
  }
}

class _AboutVisual extends StatelessWidget {
  const _AboutVisual();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 480),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: _kInk.withOpacity(0.08),
              blurRadius: 28,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: Image.asset(
            'lib/assets/logos/elp.gif',
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}

// ── How it works Section ─────────────────────────────────────────────────────

class _HowItWorksSection extends StatelessWidget {
  const _HowItWorksSection({super.key});

  static const _steps = [
    _StepData(
      number: '01',
      icon: Icons.headset_mic_rounded,
      title: 'La closeuse confirme',
      description:
          'Elle contacte le client, valide les détails et crée une commande propre et exploitable.',
      color: _kViolet,
    ),
    _StepData(
      number: '02',
      icon: Icons.delivery_dining_rounded,
      title: 'Le livreur exécute',
      description:
          'Il reçoit sa file de livraison, livre sur zone et met à jour le statut depuis son mobile.',
      color: _kPrimary,
    ),
    _StepData(
      number: '03',
      icon: Icons.analytics_rounded,
      title: 'Le partenaire pilote',
      description:
          'Il suit ses commandes, ses performances, ses paiements et ses équipes depuis son espace.',
      color: _kGreen,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 860;

    return _SectionWrapper(
      color: _kSurfaceSoft.withOpacity(0.72),
      child: Column(
        children: [
          const _SectionHeader(
            eyebrow: 'Process',
            title: 'Un flux opérationnel simple, presque naturel.',
            subtitle:
                'Chaque étape est conçue pour réduire les erreurs, accélérer les décisions et garder tout le monde parfaitement synchronisé.',
          ),
          const SizedBox(height: 62),
          wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _steps
                      .map(
                        (s) => Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: _StepCard(s),
                          ),
                        ),
                      )
                      .toList(),
                )
              : Column(
                  children: _steps
                      .map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: _StepCard(s),
                        ),
                      )
                      .toList(),
                ),
        ],
      ),
    );
  }
}

class _StepData {
  final String number;
  final IconData icon;
  final String title;
  final String description;
  final Color color;

  const _StepData({
    required this.number,
    required this.icon,
    required this.title,
    required this.description,
    required this.color,
  });
}

class _StepCard extends StatelessWidget {
  final _StepData data;

  const _StepCard(this.data);

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.of(context).size.width < 600;

    return Container(
      padding: EdgeInsets.all(compact ? 20 : 26),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.82),
        borderRadius: BorderRadius.circular(compact ? 24 : 32),
        border: Border.all(color: Colors.white),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data.number,
            style: GoogleFonts.inter(
              fontSize: compact ? 40 : 54,
              fontWeight: FontWeight.w900,
              color: data.color.withOpacity(0.14),
              letterSpacing: -3,
              height: 0.92,
            ),
          ),
          SizedBox(height: compact ? 16 : 22),
          Container(
            width: compact ? 44 : 54,
            height: compact ? 44 : 54,
            decoration: BoxDecoration(
              color: data.color,
              borderRadius: BorderRadius.circular(compact ? 18 : 22),
              boxShadow: [
                BoxShadow(
                  color: data.color.withOpacity(0.26),
                  blurRadius: 22,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Icon(data.icon, color: Colors.white, size: compact ? 20 : 24),
          ),
          SizedBox(height: compact ? 18 : 24),
          Text(
            data.title,
            style: GoogleFonts.inter(
              fontSize: compact ? 16 : 18,
              fontWeight: FontWeight.w900,
              color: _kInk,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            data.description,
            style: GoogleFonts.inter(
              fontSize: compact ? 13 : 13.5,
              color: _kMuted,
              height: 1.7,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Download Section (APK Android) ───────────────────────────────────────────

class _DownloadSection extends StatelessWidget {
  const _DownloadSection({super.key});

  Future<void> _downloadApk(BuildContext context) async {
    final raw = Env.androidApkUrl;
    final uri = Uri.parse(raw);
    try {
      final ok = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Impossible d\'ouvrir le lien : $raw')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 860;
    final compact = MediaQuery.of(context).size.width < 600;

    return _SectionWrapper(
      verticalPadding: compact ? 60 : 96,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 24 : 56,
              vertical: compact ? 36 : 64,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_kPrimary, _kPrimaryDark],
              ),
              boxShadow: [
                BoxShadow(
                  color: _kPrimary.withOpacity(0.20),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: _buildText(alignLeft: true)),
                      const SizedBox(width: 32),
                      _buildButton(context),
                    ],
                  )
                : Column(
                    children: [
                      _buildText(alignLeft: false),
                      SizedBox(height: compact ? 24 : 32),
                      _buildButton(context),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildText({required bool alignLeft}) {
    return Column(
      crossAxisAlignment:
          alignLeft ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.18),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            'Application Android',
            style: GoogleFonts.inter(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Pilotez vos opérations\ndepuis votre téléphone.',
          textAlign: alignLeft ? TextAlign.left : TextAlign.center,
          style: GoogleFonts.inter(
            color: Colors.white,
            fontSize: 30,
            fontWeight: FontWeight.w700,
            height: 1.15,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Téléchargez l\'application Express Logistics Pro pour Android et '
          'gérez commandes, livreurs, stocks et zones où que vous soyez.',
          textAlign: alignLeft ? TextAlign.left : TextAlign.center,
          style: GoogleFonts.inter(
            color: Colors.white.withOpacity(0.88),
            fontSize: 15,
            height: 1.55,
          ),
        ),
      ],
    );
  }

  Widget _buildButton(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: () => _downloadApk(context),
      icon: const Icon(Icons.android_rounded, size: 22),
      label: const Text('Télécharger l\'APK'),
      style: ElevatedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: _kPrimaryDark,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        textStyle: GoogleFonts.inter(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}

// ── Contact Section ───────────────────────────────────────────────────────────

class _CtaSection extends StatefulWidget {
  final VoidCallback onLogin;

  const _CtaSection({
    super.key,
    required this.onLogin,
  });

  @override
  State<_CtaSection> createState() => _CtaSectionState();
}

class _CtaSectionState extends State<_CtaSection> {
  static const _subjects = [
    'Demande de démo',
    'Demande de devis',
    'Support technique',
    'Partenariat',
    'Question générale',
  ];

  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _companyCtrl = TextEditingController();
  final _messageCtrl = TextEditingController();
  String? _selectedSubject;
  bool _submitted = false;
  bool _sending = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _companyCtrl.dispose();
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedSubject == null) {
      setState(() => _errorMessage = 'Veuillez sélectionner un sujet.');
      return;
    }

    if (Env.emailjsServiceId.isEmpty ||
        Env.emailjsTemplateId.isEmpty ||
        Env.emailjsPublicKey.isEmpty) {
      setState(() => _errorMessage =
          'Service email non configuré. Vérifiez les clés EmailJS dans .env.');
      return;
    }

    setState(() {
      _sending = true;
      _errorMessage = null;
    });

    try {
      final response = await http.post(
        Uri.parse('https://api.emailjs.com/api/v1.0/email/send'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'service_id': Env.emailjsServiceId,
          'template_id': Env.emailjsTemplateId,
          'user_id': Env.emailjsPublicKey,
          'template_params': {
            'from_name': _nameCtrl.text.trim(),
            'from_email': _emailCtrl.text.trim(),
            'company': _companyCtrl.text.trim(),
            'subject': _selectedSubject,
            'message': _messageCtrl.text.trim(),
          },
        }),
      );

      if (response.statusCode == 200) {
        setState(() => _submitted = true);
      } else {
        debugPrint('EmailJS error ${response.statusCode}: ${response.body}');
        setState(() => _errorMessage =
            'Erreur d\'envoi (${response.statusCode}). Veuillez réessayer.');
      }
    } catch (e) {
      debugPrint('EmailJS exception: $e');
      setState(() => _errorMessage = 'Erreur réseau. Vérifiez votre connexion.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 860;
    final compact = MediaQuery.of(context).size.width < 600;

    return _SectionWrapper(
      verticalPadding: compact ? 60 : 104,
      child: Column(
        children: [
          const _SectionHeader(
            eyebrow: 'Contact',
            title: 'Parlons de votre projet.',
            subtitle:
                'Remplissez le formulaire ci-dessous et notre équipe vous répondra sous 24h.',
          ),
          const SizedBox(height: 52),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: _submitted
                  ? _SuccessView(onReset: () {
                      _nameCtrl.clear();
                      _emailCtrl.clear();
                      _companyCtrl.clear();
                      _messageCtrl.clear();
                      setState(() {
                        _submitted = false;
                        _selectedSubject = null;
                        _errorMessage = null;
                      });
                    })
                  : Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: wide ? 48 : 24,
                        vertical: wide ? 48 : 32,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.82),
                        borderRadius: BorderRadius.circular(38),
                        border: Border.all(color: Colors.white),
                        boxShadow: [
                          BoxShadow(
                            color: _kInk.withOpacity(0.06),
                            blurRadius: 34,
                            offset: const Offset(0, 18),
                          ),
                        ],
                      ),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            if (wide)
                              Row(
                                children: [
                                  Expanded(
                                    child: _FormField(
                                      controller: _nameCtrl,
                                      label: 'Nom complet',
                                      hint: 'Jean Dupont',
                                      icon: Icons.person_outline_rounded,
                                    ),
                                  ),
                                  const SizedBox(width: 18),
                                  Expanded(
                                    child: _FormField(
                                      controller: _emailCtrl,
                                      label: 'Email professionnel',
                                      hint: 'jean@entreprise.com',
                                      icon: Icons.mail_outline_rounded,
                                      keyboardType: TextInputType.emailAddress,
                                    ),
                                  ),
                                ],
                              )
                            else ...[
                              _FormField(
                                controller: _nameCtrl,
                                label: 'Nom complet',
                                hint: 'Jean Dupont',
                                icon: Icons.person_outline_rounded,
                              ),
                              const SizedBox(height: 18),
                              _FormField(
                                controller: _emailCtrl,
                                label: 'Email professionnel',
                                hint: 'jean@entreprise.com',
                                icon: Icons.mail_outline_rounded,
                                keyboardType: TextInputType.emailAddress,
                              ),
                            ],
                            const SizedBox(height: 18),
                            if (compact) ...[
                              _FormField(
                                controller: _companyCtrl,
                                label: 'Entreprise',
                                hint: 'Nom de votre entreprise',
                                icon: Icons.business_rounded,
                              ),
                              const SizedBox(height: 18),
                              _SubjectDropdown(
                                value: _selectedSubject,
                                items: _subjects,
                                onChanged: (v) =>
                                    setState(() => _selectedSubject = v),
                              ),
                            ] else
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _FormField(
                                    controller: _companyCtrl,
                                    label: 'Entreprise',
                                    hint: 'Nom de votre entreprise',
                                    icon: Icons.business_rounded,
                                  ),
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  child: _SubjectDropdown(
                                    value: _selectedSubject,
                                    items: _subjects,
                                    onChanged: (v) =>
                                        setState(() => _selectedSubject = v),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            _MessageField(controller: _messageCtrl),
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.redAccent.withOpacity(0.3),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.error_outline_rounded,
                                      color: Colors.redAccent,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        _errorMessage!,
                                        style: GoogleFonts.inter(
                                          fontSize: 13,
                                          color: Colors.redAccent,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 28),
                            if (compact)
                              SizedBox(
                                width: double.infinity,
                                child: _PrimaryButton(
                                  label: _sending
                                      ? 'Envoi en cours…'
                                      : 'Envoyer le message',
                                  icon: _sending
                                      ? null
                                      : Icons.send_rounded,
                                  onPressed: _sending ? () {} : _onSubmit,
                                ),
                              )
                            else
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                _PrimaryButton(
                                  label: _sending
                                      ? 'Envoi en cours…'
                                      : 'Envoyer le message',
                                  icon: _sending
                                      ? null
                                      : Icons.send_rounded,
                                  onPressed: _sending ? () {} : _onSubmit,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FormField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;

  const _FormField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: _kPrimary),
            const SizedBox(width: 8),
            Text(
              label,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Ce champ est requis' : null,
          style: GoogleFonts.inter(
            fontSize: 14,
            color: _kInk,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.inter(
              fontSize: 14,
              color: _kMuted.withOpacity(0.6),
              fontWeight: FontWeight.w400,
            ),
            filled: true,
            fillColor: _kSurfaceSoft,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: _kLine, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: _kPrimary, width: 1.6),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.redAccent, width: 1.2),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.redAccent, width: 1.6),
            ),
          ),
        ),
      ],
    );
  }
}

class _SubjectDropdown extends StatelessWidget {
  final String? value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  const _SubjectDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.topic_rounded, size: 16, color: _kPrimary),
            const SizedBox(width: 8),
            Text(
              'Sujet',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: _kSurfaceSoft,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: value != null ? _kPrimary : _kLine,
              width: value != null ? 1.6 : 1,
            ),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              hint: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Text(
                  'Sélectionnez un sujet',
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    color: _kMuted.withOpacity(0.6),
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
              isExpanded: true,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              icon: Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: _kMuted,
                  size: 22,
                ),
              ),
              items: items
                  .map(
                    (item) => DropdownMenuItem(
                      value: item,
                      child: Text(
                        item,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          color: _kInk,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: onChanged,
              borderRadius: BorderRadius.circular(16),
              style: GoogleFonts.inter(
                fontSize: 14,
                color: _kInk,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MessageField extends StatelessWidget {
  final TextEditingController controller;

  const _MessageField({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.chat_bubble_outline_rounded, size: 16, color: _kPrimary),
            const SizedBox(width: 8),
            Text(
              'Message',
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _kInk,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: controller,
          maxLines: 5,
          minLines: 4,
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Ce champ est requis' : null,
          style: GoogleFonts.inter(
            fontSize: 14,
            color: _kInk,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: 'Décrivez votre besoin ou votre question…',
            hintStyle: GoogleFonts.inter(
              fontSize: 14,
              color: _kMuted.withOpacity(0.6),
              fontWeight: FontWeight.w400,
            ),
            filled: true,
            fillColor: _kSurfaceSoft,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 16,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: _kLine, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: _kPrimary, width: 1.6),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.redAccent, width: 1.2),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: Colors.redAccent, width: 1.6),
            ),
          ),
        ),
      ],
    );
  }
}

class _SuccessView extends StatelessWidget {
  final VoidCallback onReset;

  const _SuccessView({required this.onReset});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 56),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.82),
        borderRadius: BorderRadius.circular(38),
        border: Border.all(color: Colors.white),
        boxShadow: [
          BoxShadow(
            color: _kInk.withOpacity(0.06),
            blurRadius: 34,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: _kGreen.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_rounded,
              color: _kGreen,
              size: 36,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Message envoyé avec succès !',
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: _kInk,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Notre équipe vous répondra sous 24h.',
            style: GoogleFonts.inter(
              fontSize: 15,
              color: _kMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 28),
          _GhostButton(
            label: 'Envoyer un autre message',
            icon: Icons.refresh_rounded,
            onPressed: onReset,
          ),
        ],
      ),
    );
  }
}

// ── Footer ────────────────────────────────────────────────────────────────────

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 780;

    return Container(
      width: double.infinity,
      color: _kInk,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _kMaxWidth),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: wide ? 28 : 20,
              vertical: 46,
            ),
            child: Column(
              children: [
                wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Expanded(flex: 2, child: _FooterBrand()),
                          Expanded(
                            child: _FooterColumn(
                              title: 'Plateforme',
                              items: [
                                'À propos',
                                'Process',
                              ],
                            ),
                          ),
                          Expanded(
                            child: _FooterColumn(
                              title: 'Contact',
                              items: [
                                'Demander une démo',
                                'Support technique',
                                'Connexion',
                              ],
                            ),
                          ),
                        ],
                      )
                    : const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FooterBrand(),
                          SizedBox(height: 30),
                          _FooterColumn(
                            title: 'Plateforme',
                            items: [
                              'À propos',
                              'Process',
                            ],
                          ),
                          SizedBox(height: 24),
                          _FooterColumn(
                            title: 'Contact',
                            items: [
                              'Demander une démo',
                              'Support technique',
                              'Connexion',
                            ],
                          ),
                        ],
                      ),
                const SizedBox(height: 38),
                Container(height: 1, color: Colors.white.withOpacity(0.10)),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 24,
                  runSpacing: 10,
                  children: [
                    Text(
                      '© 2026 Express Logistics Pro. Tous droits réservés.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: Colors.white.withOpacity(0.38),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pushNamed(context, '/privacy'),
                      child: Text(
                        'Politique de confidentialité' ,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: Colors.white.withOpacity(0.52),
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationColor: Colors.white.withOpacity(0.22),
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pushNamed(context, '/legal'),
                      child: Text(
                        " Mentions légales",
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: Colors.white.withOpacity(0.52),
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationColor: Colors.white.withOpacity(0.22),
                        ),
                      ),
                    ),
                    if (wide)
                      Text(
                        'Développé par TreeCode',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: Colors.white.withOpacity(0.38),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FooterBrand extends StatelessWidget {
  const _FooterBrand();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _FooterLogo(),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Text(
            'Pensée pour la clarté opérationnelle.',
            style: GoogleFonts.inter(
              fontSize: 13,
              color: Colors.white.withOpacity(0.52),
              height: 1.7,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _FooterLogo extends StatelessWidget {
  const _FooterLogo();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
       
        const SizedBox(width: 10),
        Text(
          'Express Logistics Pro',
          style: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            letterSpacing: -0.4,
          ),
        ),
      ],
    );
  }
}

class _FooterColumn extends StatelessWidget {
  final String title;
  final List<String> items;

  const _FooterColumn({
    required this.title,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 14),
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              item,
              style: GoogleFonts.inter(
                fontSize: 13,
                color: Colors.white.withOpacity(0.52),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
