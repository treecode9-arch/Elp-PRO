import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_state.dart';
import '../../config/app_constants.dart';
import '../../services/auth_service.dart';
import '../../utils/helpers.dart';
import '../onboarding/onboarding_screen.dart';
import '../vitrine/vitrine_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final appState = context.read<AppState>();
      final success = await appState.signIn(
        _emailController.text.trim(),
        _passwordController.text,
      );

      if (!mounted) return;

      if (success) {
        if (!mounted) return;
        final appState2 = context.read<AppState>();
        if (appState2.requirePasswordChange) {
          Navigator.pushReplacementNamed(context, '/change-password');
        } else {
          Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
        }
      } else {
        showSnackBar(context, 'Identifiants incorrects', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      showSnackBar(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      backgroundColor: Colors.white,
      body: isWide ? _buildWideLayout() : _buildNarrowLayout(),
    );
  }

  // ── Desktop / Wide layout ──────────────────────────────────────────────────

  Widget _buildWideLayout() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFFF5F5F7),
            const Color(0xFFFFFFFF),
          ],
        ),
      ),
      child: Stack(
        children: [
          // Background logos pattern
          Positioned.fill(
            child: _buildBackgroundLogos(),
          ),
          
          // Main content
          Center(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 60),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Logo
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Image.asset('lib/assets/logos/elp.png', fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(height: 24),
                    
                    // Title
                    const Text(
                      'Express Logistics Pro',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1D1D1F),
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 48),
                    
                    // Login Card
                    Container(
                      width: 440,
                      padding: const EdgeInsets.all(48),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.black.withValues(alpha: 0.06),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 30,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: _buildFormContent(),
                    ),
                    const SizedBox(height: 24),
                    
                    // Back to home (web) / Retour à la présentation (mobile)
                    TextButton(
                      onPressed: () => Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(
                          builder: (_) => kIsWeb
                              ? const VitrineScreen()
                              : const OnboardingScreen(),
                        ),
                        (route) => false,
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                      child: Text(
                        kIsWeb
                            ? 'Retour à la page d\'accueil'
                            : 'Retour à la présentation',
                        style: TextStyle(
                          fontSize: 14,
                          color: const Color(0xFF06C),
                          fontWeight: FontWeight.w400,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackgroundLogos() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final logos = <Widget>[];
        const logoSize = 140.0;
        const spacing = 220.0;
        
        for (double y = -logoSize; y < constraints.maxHeight + logoSize; y += spacing) {
          for (double x = -logoSize; x < constraints.maxWidth + logoSize; x += spacing) {
            logos.add(
              Positioned(
                left: x,
                top: y,
                child: Opacity(
                  opacity: 0.06,
                  child: Image.asset(
                    'lib/assets/logos/elp.png',
                    width: logoSize,
                    height: logoSize,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            );
          }
        }
        
        return Stack(children: logos);
      },
    );
  }

  // ── Mobile / Narrow layout ─────────────────────────────────────────────────

  Widget _buildNarrowLayout() {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Logo
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Image.asset('lib/assets/logos/elp.png', fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Express Logistics Pro',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.41,
                    color: AppColors.label,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Connectez-vous à votre compte',
                  style: TextStyle(fontSize: 15, color: AppColors.tertiaryLabel),
                ),
                const SizedBox(height: 28),
                _buildFormContent(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Shared form ────────────────────────────────────────────────────────────

  Widget _buildFormContent() {
    final isWide = MediaQuery.of(context).size.width >= 900;
    
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Title (desktop only) ──────────────────────────────
          if (isWide) ...[
            const Text(
              'Se connecter',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.6,
                color: Color(0xFF1D1D1F),
                height: 1.1,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'avec votre compte Express Logistics Pro',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                color: const Color(0xFF86868B),
                fontWeight: FontWeight.w400,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 40),
          ],

          // ── Email ────────────────────────────────────────────
          if (!isWide) _fieldLabel('Email ou numéro'),
          if (!isWide) const SizedBox(height: 6),
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: isWide ? _appleInputDecoration(
              hint: 'Email ou numéro',
            ) : _inputDecoration(
              hint: 'votre@email.com',
              icon: Icons.mail_outline,
            ),
            style: TextStyle(
              fontSize: isWide ? 17 : 15,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.2,
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Veuillez entrer votre email';
              }
              return null;
            },
          ),
          SizedBox(height: isWide ? 12 : 16),

          // ── Password ─────────────────────────────────────────
          if (!isWide) _fieldLabel('Mot de passe'),
          if (!isWide) const SizedBox(height: 6),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            decoration: isWide ? _appleInputDecoration(
              hint: 'Mot de passe',
              suffix: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 20,
                  color: const Color(0xFF86868B),
                ),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ) : _inputDecoration(
              hint: '••••••••',
              icon: Icons.lock_outline,
              suffix: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 20,
                  color: AppColors.quaternaryLabel,
                ),
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            style: TextStyle(
              fontSize: isWide ? 17 : 15,
              fontWeight: FontWeight.w400,
              letterSpacing: -0.2,
            ),
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'Veuillez entrer votre mot de passe';
              }
              return null;
            },
          ),
          SizedBox(height: isWide ? 16 : 8),

          // ── Forgot password ──────────────────────────────────
          if (isWide)
            Center(
              child: TextButton(
                onPressed: _showForgotPasswordDialog,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  minimumSize: Size.zero,
                ),
                child: const Text(
                  'Mot de passe oublié ?',
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF06C),
                    fontWeight: FontWeight.w400,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _showForgotPasswordDialog,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  minimumSize: Size.zero,
                ),
                child: const Text(
                  'Mot de passe oublié ?',
                  style: TextStyle(fontSize: 13, color: AppColors.primary, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          SizedBox(height: isWide ? 24 : 20),

          // ── Login button ─────────────────────────────────────
          SizedBox(
            height: isWide ? 52 : 48,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: isWide ? const Color(0xFF0071E3) : null,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              child: _isLoading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CupertinoActivityIndicator(color: Colors.white),
                    )
                  : Text(
                      'Se connecter',
                      style: TextStyle(
                        fontSize: isWide ? 17 : 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: isWide ? -0.2 : -0.41,
                      ),
                    ),
            ),
          ),
          
          // ── Back to home / Retour à la présentation (mobile only) ──
          if (!isWide) ...[
            const SizedBox(height: 16),
            Center(
              child: TextButton.icon(
                onPressed: () => Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(
                        builder: (_) => kIsWeb
                            ? const VitrineScreen()
                            : const OnboardingScreen(),
                      ),
                      (route) => false,
                    ),
                icon: const Icon(Icons.arrow_back_ios, size: 14, color: AppColors.tertiaryLabel),
                label: Text(
                  kIsWeb
                      ? 'Retour à la page d\'accueil'
                      : 'Retour à la présentation',
                  style: const TextStyle(fontSize: 13, color: AppColors.tertiaryLabel),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _fieldLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.secondaryLabel,
          letterSpacing: 0.1,
        ),
      ),
    );
  }

  InputDecoration _appleInputDecoration({
    required String hint,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: const Color(0xFF86868B),
        fontSize: 17,
        fontWeight: FontWeight.w400,
        letterSpacing: -0.2,
      ),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.8),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: const Color(0xFFD2D2D7),
          width: 1,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: const Color(0xFFD2D2D7),
          width: 1,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(
          color: const Color(0xFF0071E3),
          width: 2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Color(0xFFFF3B30),
          width: 2,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Color(0xFFFF3B30),
          width: 2,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
    Widget? suffix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.quaternaryLabel, fontSize: 15),
      prefixIcon: Icon(icon, size: 20, color: AppColors.tertiaryLabel),
      suffixIcon: suffix,
      filled: true,
      fillColor: AppColors.secondaryFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
        borderSide: BorderSide(color: AppColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
    );
  }

  // ── Forgot password dialog ─────────────────────────────────────────────────

  void _showForgotPasswordDialog() {
    final emailCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Réinitialiser le mot de passe',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Entrez votre adresse email pour recevoir un lien de réinitialisation.',
              style: TextStyle(fontSize: 14, color: AppColors.tertiaryLabel),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: _inputDecoration(hint: 'votre@email.com', icon: Icons.email_outlined),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler', style: TextStyle(color: AppColors.tertiaryLabel)),
          ),
          ElevatedButton(
            onPressed: () async {
              final email = emailCtrl.text.trim();
              if (email.isEmpty) {
                showSnackBar(ctx, 'Veuillez saisir votre email', isError: true);
                return;
              }
              try {
                await AuthService().sendPasswordResetEmail(email);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  showSnackBar(
                    context,
                    'Si un compte existe pour cet email, un lien de réinitialisation a été envoyé.',
                  );
                }
              } catch (e) {
                if (mounted) {
                  showSnackBar(context, e.toString(), isError: true);
                }
              }
            },
            style: ElevatedButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
  }
}
