import 'package:flutter/material.dart';
import 'package:flutter_epass_package/flutter_epass_package.dart';

/// Host-owned portal metadata. ePass only receives the alias; all labels and
/// host endpoints remain in this application.
class HostPortal {
  const HostPortal({
    required this.alias,
    required this.label,
    required this.loginRoute,
    required this.registerRoute,
    required this.loginEndpoint,
    required this.registerEndpoint,
    required this.publicKeyEndpoint,
    required this.accentColor,
    required this.icon,
  });

  final String alias;
  final String label;
  final String loginRoute;
  final String registerRoute;
  final String loginEndpoint;
  final String registerEndpoint;
  final String publicKeyEndpoint;
  final Color accentColor;
  final IconData icon;

  static const developer = HostPortal(
    alias: 'user_alias',
    label: 'Developer Portal',
    loginRoute: '/developer/login',
    registerRoute: '/developer/register',
    loginEndpoint: '/host/auth/login-encrypted',
    registerEndpoint: '/host/auth/register-encrypted',
    publicKeyEndpoint: '/host/auth/public-key',
    accentColor: Color(0xFF0284C7),
    icon: Icons.terminal_rounded,
  );

  static const customer = HostPortal(
    alias: 'customer',
    label: 'Customer Portal',
    loginRoute: '/customer/login',
    registerRoute: '/customer/register',
    loginEndpoint: '/customer/auth/login-encrypted',
    registerEndpoint: '/customer/auth/register-encrypted',
    publicKeyEndpoint: '/customer/auth/public-key',
    accentColor: Color(0xFF059669),
    icon: Icons.person_outline_rounded,
  );

  static const airport = HostPortal(
    alias: 'airport',
    label: 'Airport Gate Portal',
    loginRoute: '/airport/mode',
    registerRoute: '/airport/mode',
    loginEndpoint: '/api/airport/gate-token/claim',
    registerEndpoint: '/api/airport/gate-token/claim',
    publicKeyEndpoint: '/host/auth/public-key',
    accentColor: Color(0xFF2563EB),
    icon: Icons.flight_takeoff_rounded,
  );

  static const all = <HostPortal>[developer, customer, airport];

  static HostPortal fromAlias(String alias) {
    final normalized = alias.trim();
    for (final portal in all) {
      if (portal.alias == normalized) {
        return portal;
      }
    }
    throw StateError('No host portal is implemented for alias "$normalized".');
  }

  /// The package configuration is the only source of dashboard route paths.
  String get dashboardRoute =>
      FlutterEpassPackageConfig.getDashboardRoute(alias);
}
