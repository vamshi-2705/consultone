import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:frontend/app_route_observer.dart';
import 'package:frontend/core/navigation/app_router.dart';
import 'package:frontend/core/navigation/app_routes.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/firebase_api.dart';
import 'package:frontend/firebase_options.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(handleBackgroundMessage);
    }
  } catch (e) {
    // ignore: avoid_print
    print("Firebase init error: $e");
  }
  runApp(const ProviderScope(child: MainApp()));
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'ConsultOne AI',
      theme: AppTheme.buildClinicalTheme(),
      navigatorObservers: [routeObserver],
      onGenerateRoute: AppRouter.onGenerateRoute,
      home: const SplashScreen(),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _routeInitial();
  }

  Future<void> _routeInitial() async {
    await Future.delayed(const Duration(milliseconds: 500));
    String initialName =
        WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    if (kIsWeb && Uri.base.fragment.isNotEmpty) {
      final frag = Uri.base.fragment;
      initialName = frag.startsWith('/') ? frag : '/$frag';
    } else if (kIsWeb &&
        initialName == '/' &&
        (Uri.base.path == AppRoutes.login || Uri.base.path == AppRoutes.start)) {
      initialName = Uri.base.toString();
    }
    final initialUri = Uri.tryParse(initialName);
    final initialPath = initialUri?.path ?? '';
    final hasExplicitAuthRoute =
        initialPath == AppRoutes.login ||
        initialPath == AppRoutes.start ||
        initialPath == AppRoutes.familyInvite ||
        initialPath == AppRoutes.superAdminLogin ||
        initialPath.startsWith(AppRoutes.superAdmin);

    if (!mounted) return;
    if (hasExplicitAuthRoute) {
      Navigator.of(context).pushReplacementNamed(initialName);
      return;
    }

    final token = await TokenStorage.getToken();
    if (!mounted) return;
    if (token != null && token.isNotEmpty) {
      try {
        await FirebaseApi().initNotifications(context);
      } catch (_) {}
      if (!mounted) return;
      final targetRoute = (initialPath.isNotEmpty && initialPath != '/')
          ? initialName
          : AppRoutes.dashboard;
      Navigator.of(context).pushReplacementNamed(targetRoute);
    } else {
      Navigator.of(context).pushReplacementNamed(AppRoutes.start);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset(
                'assets/images/logo.png',
                height: 96,
                width: 96,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  height: 96,
                  width: 96,
                  color: AppColors.brandPrimary,
                  child: const Icon(
                    LucideIcons.stethoscope,
                    size: 42,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'ConsultOne AI',
              style: GoogleFonts.poppins(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Healthcare Intelligence & Clinical Monitoring',
              style: GoogleFonts.manrope(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
