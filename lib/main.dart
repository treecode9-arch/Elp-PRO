import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_maps_flutter_android/google_maps_flutter_android.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';

import 'config/app_theme.dart';
import 'providers/app_state.dart';
import 'providers/commande_cache_provider.dart';
import 'models/commande.dart';
import 'models/enums.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/change_password_screen.dart';
import 'screens/admin/admin_dashboard.dart';
import 'screens/closeuse/closeuse_dashboard.dart';
import 'screens/livreur/livreur_dashboard.dart';
import 'screens/partenaire/partenaire_dashboard.dart';
import 'screens/gestionnaire_stock/gestionnaire_stock_dashboard.dart';
import 'screens/secretaire/secretaire_dashboard.dart';
import 'screens/shared/commande_detail_screen.dart';
import 'screens/shared/notifications_screen.dart';
import 'screens/vitrine/vitrine_screen.dart';
import 'screens/vitrine/legal_screen.dart';
import 'services/app_state_restoration_service.dart';
import 'services/commande_service.dart';
import 'services/notification_service.dart';
import 'models/commande.dart';
import 'widgets/deleted_product_banner.dart';
import 'widgets/connectivity_banner.dart';

late bool _onboardingComplete;
final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── Parallel initialization for faster startup ─────────────────────────────
  // Run independent initializations concurrently to reduce startup time
  
  final futures = <Future>[
    // Initialize Firebase (required)
    Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform),
    // Load preferences (fast)
    SharedPreferences.getInstance(),
  ];

  // Google Maps initialization (only on mobile)
  if (!kIsWeb) {
    final mapsImpl = GoogleMapsFlutterPlatform.instance;
    if (mapsImpl is GoogleMapsFlutterAndroid) {
      futures.add(mapsImpl.initializeWithRenderer(AndroidMapRenderer.legacy));
    }
    // Load .env file
    try {
      futures.add(dotenv.load(fileName: '.env'));
    } catch (e) {
      debugPrint('dotenv.load FAILED: $e');
    }
  } else {
    // Web env config
    try {
      futures.add(dotenv.load(fileName: 'env.config'));
    } catch (e) {
      debugPrint('dotenv.load FAILED: $e');
    }
  }

  // Wait for all initializations to complete
  await Future.wait(futures);

  // ── Enable Firestore offline persistence ──────────────────────────────────
  // Mobile: enabled by default. Web: must be explicitly enabled.
  // This allows the app to work fully offline (like WhatsApp).
  if (kIsWeb) {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  } else {
    FirebaseFirestore.instance.settings = const Settings(
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  }

  // ── Register FCM background handler ────────────────────────────────────────
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // ── Check onboarding status ───────────────────────────────────────────────
  final prefs = await SharedPreferences.getInstance();
  _onboardingComplete = prefs.getBool('onboarding_complete') ?? false;
  
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  Route<void> _buildCommandeDetailRoute(String commandeId) {
    return MaterialPageRoute<void>(
      builder: (_) => StreamBuilder<Commande?>(
        stream: CommandeService().streamCommandeById(commandeId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final commande = snapshot.data;
          if (commande == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Commande')),
              body: const Center(
                child: Text('Commande introuvable ou inaccessible'),
              ),
            );
          }
          return CommandeDetailScreen(commande: commande);
        },
      ),
    );
  }

  void _openNotificationTarget(RemoteMessage message) {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;

    final commandeId = message.data['commandeId'];
    if (commandeId is String && commandeId.isNotEmpty) {
      navigator.push(_buildCommandeDetailRoute(commandeId));
      return;
    }

    navigator.pushNamed('/notifications');
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            final state = AppState();
            state.initializeUser(); // restore session if already logged in
            return state;
          },
        ),
        ChangeNotifierProvider(create: (_) => CommandeCacheProvider()),
      ],
      child: Consumer<AppState>(
        builder: (context, appState, _) {
          // Clear commande cache on logout
          if (!appState.isLoggedIn && !appState.isLoading) {
            context.read<CommandeCacheProvider>().clear();
          }
          AppState.onNotificationTap = _openNotificationTarget;
          return MaterialApp(
            navigatorKey: _navigatorKey,
            title: 'Express Logistics Pro',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: ThemeMode.light,
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [
              Locale('fr'),
              Locale('en'),
            ],
            locale: const Locale('fr'),
            builder: (context, child) => ConnectivityBanner(child: child!),
            home: _buildHome(appState),
            routes: {
              '/login': (_) => const LoginScreen(),
              '/onboarding': (_) => const OnboardingScreen(),
              '/notifications': (_) => const NotificationsScreen(),
              '/change-password': (_) => const ChangePasswordScreen(),
              '/privacy': (_) => const LegalScreen(initialTab: 'privacy'),
              '/legal': (_) => const LegalScreen(initialTab: 'legal'),
              '/account-deletion': (_) =>
                  const LegalScreen(initialTab: 'data-deletion'),
            },
          );
        },
      ),
    );
  }

  Widget _buildHome(AppState appState) {
    // Web : afficher le site vitrine
    if (kIsWeb && appState.currentUser == null && !appState.isLoading) {
      return const VitrineScreen();
    }
    // Branded splash screen while checking session (first launch only)
    if (appState.isLoading) {
      return const _BrandedSplash();
    }
    // Utilisateur connecté → dashboard direct (pas d'onboarding)
    if (appState.currentUser != null) {
      if (appState.requirePasswordChange) {
        return const ChangePasswordScreen();
      }
      return DeletedProductBanner(
        child: _DeepNavRestorer(
          navigatorKey: _navigatorKey,
          child: _buildDashboard(appState.userRole),
        ),
      );
    }
    // Utilisateur non connecté → onboarding si pas encore vu, sinon login
    if (!_onboardingComplete) {
      return const OnboardingScreen();
    }
    return const LoginScreen();
  }

  Widget _buildDashboard(UserRole? role) {
    switch (role) {
      case UserRole.admin:
        return const AdminDashboard();
      case UserRole.closeuse:
        return const CloseuseDashboard();
      case UserRole.livreur:
        return const LivreurDashboard();
      case UserRole.partenaire:
        return const PartenaireDashboard();
      case UserRole.gestionnaireStock:
        return const GestionnaireStockDashboard();
      case UserRole.secretaire:
        return const SecretaireDashboard();
      default:
        return const LoginScreen();
    }
  }
}

class _DeepNavRestorer extends StatefulWidget {
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  const _DeepNavRestorer({required this.navigatorKey, required this.child});

  @override
  State<_DeepNavRestorer> createState() => _DeepNavRestorerState();
}

class _DeepNavRestorerState extends State<_DeepNavRestorer> {
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    if (!_checked) {
      _checked = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _restoreDeepNav());
    }
  }

  Future<void> _restoreDeepNav() async {
    final service = AppStateRestorationService();
    final commandeId = await service.getLastCommandeId();
    if (commandeId != null && commandeId.isNotEmpty) {
      final navigator = widget.navigatorKey.currentState;
      if (navigator != null && mounted) {
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => StreamBuilder<Commande?>(
              stream: CommandeService().streamCommandeById(commandeId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  );
                }
                final commande = snapshot.data;
                if (commande == null) {
                  return Scaffold(
                    appBar: AppBar(title: const Text('Commande')),
                    body: const Center(child: Text('Commande introuvable')),
                  );
                }
                return CommandeDetailScreen(commande: commande);
              },
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _BrandedSplash extends StatelessWidget {
  const _BrandedSplash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              'lib/assets/logos/elp.png',
              width: 120,
              height: 120,
            ),
            const SizedBox(height: 24),
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ],
        ),
      ),
    );
  }
}
