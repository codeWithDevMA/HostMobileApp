import 'package:flutter/material.dart';
import 'package:cross_app_auth/cross_app_auth.dart';
import 'package:flutter_epass_package/flutter_epass_package.dart';
import 'services/app_file_logger.dart';
import 'services/host_security_service.dart';
import 'models/host_portal.dart';
import 'screens/host_login_screen.dart';
import 'screens/host_register_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/portal_selection_screen.dart';
import 'screens/airport_gate_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppFileLogger.init();
  AppFileLogger.log('MAIN', '=== Application Launching ===');

  // Wire cross_app_auth and FlutterEpassPackage logs directly to on-device persistent file
  CrossAppAuthSender.onLog = (msg) => AppFileLogger.log('CROSS_APP', msg);
  FlutterEpassPackageConfig.onLog = (msg) =>
      AppFileLogger.log('EPASS_PKG', msg);

  // Initialize cross-app auth sender early
  await CrossAppAuthSender.init();

  await FlutterEpassPackageConfig.ensureLoaded();
  final restoredRoute = await EpassRouteMemory.getRestoredRoute();
  final restoredCallbackHostModel =
      await EpassRouteMemory.getRestoredCallbackHostModel();
  if ((restoredRoute == null) != (restoredCallbackHostModel == null)) {
    throw StateError('Stored ePass route recovery state is incomplete.');
  }
  if (restoredRoute != null && restoredCallbackHostModel != null) {
    final portal = HostPortal.fromAlias(restoredCallbackHostModel);
    if (restoredRoute != EpassRouteMemory.epassRoute &&
        restoredRoute != portal.dashboardRoute) {
      throw StateError('Stored ePass route does not match its host portal.');
    }
    HostSecurityService.activatePortal(portal.alias);
  }
  AppFileLogger.log('MAIN', 'Restored route from memory: $restoredRoute');

  final initialRoute = (restoredRoute != null && restoredRoute.isNotEmpty)
      ? restoredRoute
      : '/';
  AppFileLogger.log('MAIN', 'Resolved initialRoute: $initialRoute');

  EpassHostSecurityMixin.rootScaffoldMessengerKey =
      HostApp.rootScaffoldMessengerKey;

  runApp(HostApp(initialRoute: initialRoute));
}

class HostApp extends StatefulWidget {
  const HostApp({super.key, required this.initialRoute});

  final String initialRoute;
  static final rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  State<HostApp> createState() => _HostAppState();
}

class _HostAppState extends State<HostApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppFileLogger.log(
      'HOST_APP',
      'HostApp initialized with route: ${widget.initialRoute}',
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AppFileLogger.log(
      'LIFECYCLE',
      'HostApp lifecycle state changed to: $state',
    );
  }

  Widget _buildEpassAuthPage(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map && args['callback_host_model'] is String) {
      final model = (args['callback_host_model'] as String).trim();
      if (model.isNotEmpty) {
        HostSecurityService.activatePortal(model);
      }
    }

    return EpassAuthPage(
      dashboardRoute: HostSecurityService.dashboardRoute,
      onSuccess: (ctx, result) async {
        final hostToken = result.token?.trim() ?? '';
        final isTokenMissing = result.action != 'update' && hostToken.isEmpty;

        if (hostToken.isNotEmpty) {
          await HostSecurityService().storeToken(hostToken);
        }

        HostApp.rootScaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              isTokenMissing
                  ? (result.message.isNotEmpty
                        ? result.message
                        : 'Authentication succeeded but host token was not returned.')
                  : result.action == 'register'
                  ? 'Registration completed successfully.'
                  : result.action == 'update'
                  ? (result.message.isNotEmpty
                        ? result.message
                        : 'Passport updated successfully! Please log in again with your new passport.')
                  : 'Login completed successfully.',
            ),
            backgroundColor: isTokenMissing
                ? const Color(0xFFF43F5E)
                : result.action == 'update'
                ? const Color(0xFF0284C7)
                : const Color(0xFF16A34A),
            behavior: SnackBarBehavior.floating,
          ),
        );
        // On update, tokens are revoked by backend and user stays on page to re-login.
        if (result.action == 'update') {
          return true;
        }

        // On login and register, proceed only if hostToken was returned
        return hostToken.isNotEmpty;
      },
    );
  }

  Widget _routeFor(String route, BuildContext context) {
    switch (route) {
      case '/':
        return const PortalSelectionScreen();
      case '/epass':
        return _buildEpassAuthPage(context);
      case '/developer/login':
        return const HostLoginScreen(portal: HostPortal.developer);
      case '/developer/register':
        return const HostRegisterScreen(portal: HostPortal.developer);
      case '/customer/login':
        return const HostLoginScreen(portal: HostPortal.customer);
      case '/customer/register':
        return const HostRegisterScreen(portal: HostPortal.customer);
      case '/developer/dashboard':
        return const DashboardScreen(portal: HostPortal.developer);
      case '/customer/dashboard':
        return const DashboardScreen(portal: HostPortal.customer);
      case '/airport/mode':
        return const AirportGateScreen();
      default:
        throw StateError('No Flutter route is implemented for "$route".');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: HostApp.rootScaffoldMessengerKey,
      title: 'ePass Identity Gateway',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily:
            'Outfit', // A modern font, defaults to system sans-serif if not found
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2563EB),
          brightness: Brightness.dark,
          surface: const Color(0xFF0F172A),
          onSurface: Colors.white,
        ),
      ),
      initialRoute: widget.initialRoute,
      onGenerateInitialRoutes: (initialRouteName) {
        return [
          MaterialPageRoute(
            settings: RouteSettings(name: initialRouteName),
            builder: (context) => _routeFor(initialRouteName, context),
          ),
        ];
      },
      routes: {
        '/': (context) => const PortalSelectionScreen(),
        '/epass': (context) => _buildEpassAuthPage(context),
        '/developer/login':
            (context) => const HostLoginScreen(portal: HostPortal.developer),
        '/developer/register':
            (context) => const HostRegisterScreen(portal: HostPortal.developer),
        '/customer/login':
            (context) => const HostLoginScreen(portal: HostPortal.customer),
        '/customer/register':
            (context) => const HostRegisterScreen(portal: HostPortal.customer),
        '/developer/dashboard':
            (context) => const DashboardScreen(portal: HostPortal.developer),
        '/customer/dashboard':
            (context) => const DashboardScreen(portal: HostPortal.customer),
        '/airport/mode': (context) => const AirportGateScreen(),
      },
    );
  }
}
