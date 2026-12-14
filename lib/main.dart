import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'screens/auth_screen.dart';
import 'screens/construction_calculator_screen.dart';
import 'screens/home_screen.dart';
import 'screens/live_property_recorder_screen.dart';
import 'services/database_service.dart';
import 'widgets/interactive_logo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    await Firebase.initializeApp();
  }
  runApp(const PrimeEstateApp());
}

class PrimeEstateApp extends StatelessWidget {
  const PrimeEstateApp({super.key});

  bool get _isSupportedMobileDevice {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Prime Estate',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F2254),
          primary: const Color(0xFF0F2254),
          secondary: const Color(0xFFD4AF37),
          surface: const Color(0xFFF1F5F9),
        ),
        scaffoldBackgroundColor: const Color(0xFFF1F5F9),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0F2254),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      home: _isSupportedMobileDevice
          ? const _InteractiveSplashScreen()
          : const _UnsupportedPlatformScreen(),
    );
  }
}

class _InteractiveSplashScreen extends StatefulWidget {
  const _InteractiveSplashScreen();

  @override
  State<_InteractiveSplashScreen> createState() =>
      _InteractiveSplashScreenState();
}

class _InteractiveSplashScreenState extends State<_InteractiveSplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2200), () async {
      if (!mounted) return;
      final existingUser = await DatabaseService.getCurrentUser();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 500),
          pageBuilder: (_, __, ___) => existingUser != null
              ? const MainNavigationShell()
              : const AuthScreen(),
          transitionsBuilder: (_, animation, __, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF0A193D),
      body: Center(
        child: InteractivePrimeLogo(size: 135, showLabel: true),
      ),
    );
  }
}

class _UnsupportedPlatformScreen extends StatelessWidget {
  const _UnsupportedPlatformScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F2254),
      body: Center(
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.phonelink_erase, size: 60, color: Color(0xFFB91C1C)),
              SizedBox(height: 16),
              Text(
                'Mobile Device Required',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F2254),
                ),
              ),
              SizedBox(height: 8),
              Text(
                'Prime Estate runs exclusively on Android & iOS mobile hardware with live GPS & camera verification.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0;
  int _homeRefreshKey = 0;

  Future<void> _onTabSelected(int index) async {
    if (index == 1) {
      final user = await DatabaseService.getCurrentUser();
      if (user == null) {
        if (!mounted) return;
        final loggedIn = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => const AuthScreen(
              allowGuest: false,
              promptMessage:
                  'Sign in or create an account to record & publish a live property ad.',
            ),
          ),
        );
        if (loggedIn != true) return;
      }
    }
    if (mounted) {
      setState(() {
        _selectedIndex = index;
        if (index == 0) _homeRefreshKey++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(key: ValueKey(_homeRefreshKey)),
      LivePropertyRecorderScreen(
        onBack: () => setState(() => _selectedIndex = 0),
        onAdPublished: () {
          setState(() {
            _selectedIndex = 0;
            _homeRefreshKey++;
          });
        },
      ),
      ConstructionCalculatorScreen(
        onBack: () => setState(() => _selectedIndex = 0),
      ),
    ];

    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: screens),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F2254).withValues(alpha: 0.12),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          backgroundColor: Colors.white,
          indicatorColor: const Color(0xFFD4AF37).withValues(alpha: 0.25),
          onDestinationSelected: _onTabSelected,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.explore_outlined, color: Color(0xFF475569)),
              selectedIcon: Icon(Icons.explore, color: Color(0xFF0F2254)),
              label: 'Marketplace',
            ),
            NavigationDestination(
              icon: Icon(Icons.videocam_outlined, color: Color(0xFF475569)),
              selectedIcon: Icon(Icons.videocam, color: Color(0xFF0F2254)),
              label: 'Post Live Ad',
            ),
            NavigationDestination(
              icon: Icon(Icons.architecture_outlined, color: Color(0xFF475569)),
              selectedIcon: Icon(Icons.architecture, color: Color(0xFF0F2254)),
              label: 'Cost Estimator',
            ),
          ],
        ),
      ),
    );
  }
}