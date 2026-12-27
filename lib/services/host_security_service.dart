import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_epass_package/flutter_epass_package.dart';
import 'package:http/http.dart' as http;

import '../models/host_portal.dart';

/// Host Security Service for Test Flutter Project.
///
/// Mixes in [EpassHostSecurityMixin] from `flutter_epass_package` to inherit:
/// - 1-step direct gateway authentication and session lifecycle (`storeToken`, `getToken`).
/// - 1-line biometric linking (`linkWithEpass`) and password change (`changePasswordWithEpass`).
/// - Automatic freeze/cold-boot recovery (`autoRecoverPendingFlow`).
/// - Secure token lifecycle (`storeToken`, `getToken`, `clearToken`, `isLoggedIn`).
/// - Dynamic multi-dashboard route resolution (`resolveRecoveryRoute`, `dashboardRoute`).
///
/// This file ONLY contains host app-specific endpoints (Developer profile CRUD, etc.).
class HostSecurityService with EpassHostSecurityMixin {
  HostSecurityService({PassportAuthService? authService}) {
    if (authService != null) {
      // Allows injecting custom test auth services if needed.
    }
  }

  static String resolveRecoveryRoute({
    String? recoveryRoute,
    BuildContext? context,
  }) =>
      EpassHostSecurityMixin.resolveRecoveryRoute(
        recoveryRoute: recoveryRoute,
        context: context,
      );

  static String get dashboardRoute => EpassHostSecurityMixin.dashboardRoute;

  /// Selects an explicit host portal before any token, ePass, or host API call.
  /// The package only sees the configured alias; endpoint ownership stays here.
  static void activatePortal(String alias) {
    final portal = HostPortal.fromAlias(alias);
    FlutterEpassPackageConfig.setCallbackHostModel(portal.alias);
    EpassHostSecurityMixin.hostPublicKeyEndpoint = portal.publicKeyEndpoint;
    EpassHostSecurityMixin.changePasswordEndpoint =
        '/api/auth/profile/change-password-encrypted';
    EpassHostSecurityMixin.linkPassportEndpoint =
        '/api/auth/profile/link-passport';
  }

  HostPortal _activePortal() {
    final alias = FlutterEpassPackageConfig.callbackHostModel.trim();
    if (alias.isEmpty) {
      throw StateError('Select a host portal before making a host request.');
    }
    final portal = HostPortal.fromAlias(alias);
    activatePortal(portal.alias);
    return portal;
  }

  Map<String, String> _jsonHeaders({
    required HostPortal portal,
    String? token,
    bool mobileClient = false,
  }) => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'X-Callback-Host-Model': portal.alias,
    if (mobileClient) 'X-Host-Client': 'mobile',
    if (token != null && token.trim().isNotEmpty)
      'Authorization': 'Bearer ${token.trim()}',
  };

  /// Global host endpoint overrides:
  static String get hostPublicKeyEndpoint =>
      EpassHostSecurityMixin.hostPublicKeyEndpoint;
  static set hostPublicKeyEndpoint(String val) =>
      EpassHostSecurityMixin.hostPublicKeyEndpoint = val;

  static String get changePasswordEndpoint =>
      EpassHostSecurityMixin.changePasswordEndpoint;
  static set changePasswordEndpoint(String val) =>
      EpassHostSecurityMixin.changePasswordEndpoint = val;

  static String get linkPassportEndpoint =>
      EpassHostSecurityMixin.linkPassportEndpoint;
  static set linkPassportEndpoint(String val) =>
      EpassHostSecurityMixin.linkPassportEndpoint = val;

  String get baseUrl => FlutterEpassPackageConfig.authBaseUrl;
  /// Fetches host profile details and visibility settings from `/api/auth/profile`.
  Future<Map<String, dynamic>> fetchProfile() async {
    try {
      final portal = _activePortal();
      final token = await getToken();
      if (token == null || token.trim().isEmpty) {
        return {'success': false, 'message': 'No authentication token available.'};
      }
      final uri = resolveEndpoint('/api/auth/profile').replace(
        queryParameters: {'callback_host_model': portal.alias},
      );
      final response = await http
          .get(
            uri,
            headers: _jsonHeaders(portal: portal, token: token),
          )
          .timeout(const Duration(seconds: 30));
      final data = decodeJsonSafely(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        await resetTokenFailureCount();
        return {
          'success': true,
          'profile': (data['profile'] is Map)
              ? Map<String, dynamic>.from(data['profile'])
              : <String, dynamic>{},
          'visibility': (data['visibility'] is Map)
              ? Map<String, dynamic>.from(data['visibility'])
              : <String, dynamic>{},
          'message': data['message'],
        };
      }

      if (response.statusCode == 401 || response.statusCode == 403) {
        await incrementTokenFailureCount();
      }

      return {
        'success': false,
        'redirect': data['redirect'],
        'message': data['message']?.toString() ??
            fallbackHttpErrorMessage(response.statusCode, response.body),
      };
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }

  /// Fetches the currently authenticated host user profile by delegating to [fetchProfile].
  Future<Map<String, dynamic>?> getCurrentUser() async {
    final res = await fetchProfile();
    if (res['success'] == true && res['profile'] is Map) {
      final profile = Map<String, dynamic>.from(res['profile']);
      return profile.isNotEmpty ? profile : null;
    }
    return null;
  }

  /// Updates host profile details.
  Future<Map<String, dynamic>> updateProfile({
    required Map<String, dynamic> profileData,
  }) async {
    try {
      final portal = _activePortal();
      final token = await getToken();
      final response = await http
          .post(
            resolveEndpoint('/api/auth/profile/update'),
            headers: _jsonHeaders(portal: portal, token: token),
            body: jsonEncode(profileData),
          )
          .timeout(const Duration(seconds: 30));
      final data = decodeJsonSafely(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['success'] == true) {
        return {
          'success': true,
          'message': data['message'],
          if (data['profile'] is Map) 'profile': data['profile'],
        };
      }
      return {
        'success': false,
        'message': data['message']?.toString() ??
            fallbackHttpErrorMessage(response.statusCode, response.body),
      };
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }

  /// Toggles profile field visibility settings.
  Future<Map<String, dynamic>> toggleVisibility(String key, bool value) async {
    try {
      final portal = _activePortal();
      final token = await getToken();
      final response = await http
          .post(
            resolveEndpoint('/api/auth/profile/visibility'),
            headers: _jsonHeaders(portal: portal, token: token),
            body: jsonEncode({key: value}),
          )
          .timeout(const Duration(seconds: 30));
      final data = decodeJsonSafely(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['success'] == true) {
        return {'success': true, 'message': data['message']};
      }
      return {
        'success': false,
        'message': data['message']?.toString() ??
            fallbackHttpErrorMessage(response.statusCode, response.body),
      };
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }

  /// Logs out the user and clears tokens.
  Future<Map<String, dynamic>> logout() async {
    await clearToken();
    return {'success': true, 'message': 'Logged out successfully.'};
  }

  /// Deletes the authenticated user account with encrypted ECDH confirmation.
  Future<Map<String, dynamic>> deleteAccount({
    required String deleteConfirmation,
  }) async {
    if (deleteConfirmation != 'DELETE') {
      return {
        'success': false,
        'message': 'Type DELETE exactly to confirm account deletion.',
      };
    }

    try {
      final portal = _activePortal();
      final token = await getToken();
      if (token == null || token.trim().isEmpty) {
        return {
          'success': false,
          'message': 'No authentication token available.',
        };
      }

      final payload = await encryptPayloadForHost(
        {'delete_confirmation': deleteConfirmation},
      );

      final response = await http
          .post(
            resolveEndpoint('/api/auth/profile/delete-encrypted'),
            headers: _jsonHeaders(portal: portal, token: token),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 30));

      final data = decodeJsonSafely(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['success'] == true) {
        await clearToken();
        return {
          'success': true,
          'message':
              data['message']?.toString() ?? 'Account deleted successfully.',
          'redirect': data['redirect']?.toString(),
        };
      }

      return {
        'success': false,
        'message': extractApiErrorMessage(data) ??
            fallbackHttpErrorMessage(response.statusCode, response.body),
        'errors': data['errors'],
        'code': data['code'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }

  /// Toggles password login capability with encrypted ECDH request.
  Future<Map<String, dynamic>> togglePasswordLogin(bool enabled) async {
    try {
      final portal = _activePortal();
      final token = await getToken();
      if (token == null || token.trim().isEmpty) {
        return {
          'success': false,
          'message': 'No authentication token available.',
        };
      }

      final payload = await encryptPayloadForHost(
        {'password_login_enabled': enabled},
      );

      final response = await http
          .post(
            resolveEndpoint('/api/auth/profile/toggle-password-login-encrypted'),
            headers: {
              ..._jsonHeaders(portal: portal, token: token),
              'X-Auth-Token': token.trim(),
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 15));

      final data = decodeJsonSafely(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['success'] == true) {
        return {
          'success': true,
          'message': data['message'],
          'password_login_enabled': data['password_login_enabled'],
        };
      }

      return {
        'success': false,
        'message': data['message']?.toString() ??
            'Request failed with status ${response.statusCode}.',
      };
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }

  /// Logs in with email and password via encrypted ECDH envelope.
  Future<Map<String, dynamic>> loginWithEmailPassword({
    required String email,
    required String password,
  }) async {
    try {
      final portal = _activePortal();
      final payload = await encryptPayloadForHost(
        {'email': email, 'password': password},
      );

      final response = await http
          .post(
            resolveEndpoint(portal.loginEndpoint),
            headers: _jsonHeaders(portal: portal, mobileClient: true),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 30));

      final data = decodeJsonSafely(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['success'] == true) {
        final token = data['token']?.toString();
        if (token != null && token.isNotEmpty) {
          await storeToken(token);
        }
        return {
          'success': true,
          'message': data['message'] ?? 'Login successful.',
          'token': token,
          'user': data['user'],
        };
      }

      return {
        'success': false,
        'message': data['message']?.toString() ??
            'Login failed with status ${response.statusCode}.',
      };
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }

  static const String _airportClaimContextKey = 'airport_gate_claim_context';

  /// Claims a one-time Airport Gate Cement Token decoded from the gate QR,
  /// storing the returned per-claim secret in the isolated `airport` token slot
  /// so `EpassLinkCard` (`Start Linking`) unlocks biometric linking on this phone.
  Future<Map<String, dynamic>> claimAirportGateToken(String cementToken) async {
    try {
      HostSecurityService.activatePortal(HostPortal.airport.alias);
      final normalizedToken = cementToken.trim().toLowerCase();
      final response = await http
          .post(
            resolveEndpoint('/api/airport/gate-token/claim'),
            headers: _jsonHeaders(
              portal: HostPortal.airport,
              mobileClient: true,
            ),
            body: jsonEncode({'cement_token': normalizedToken}),
          )
          .timeout(const Duration(seconds: 30));

      final data = decodeJsonSafely(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['success'] == true) {
        final claimSecret = data['claim_secret']?.toString().trim() ?? '';
        if (claimSecret.isEmpty) {
          return {
            'success': false,
            'message': 'Airport Gate claim succeeded without a claim secret.',
          };
        }

        await storeToken(claimSecret);
        final traveler = data['traveler'] is Map
            ? Map<String, dynamic>.from(data['traveler'] as Map)
            : <String, dynamic>{};
        await storePendingData(_airportClaimContextKey, {
          'traveler': traveler,
        });

        return {
          'success': true,
          'message':
              data['message']?.toString() ??
              'Gate QR accepted. Start ePass linking on your phone.',
          'claim_secret': claimSecret,
          'traveler': traveler,
        };
      }

      return {
        'success': false,
        'code': data['code']?.toString(),
        'message':
            extractApiErrorMessage(data) ??
            data['message']?.toString() ??
            fallbackHttpErrorMessage(response.statusCode, response.body),
      };
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }

  Future<Map<String, dynamic>?> readAirportGateClaimContext() =>
      readPendingData(_airportClaimContextKey);

  Future<void> clearAirportGateClaimSession() async {
    HostSecurityService.activatePortal(HostPortal.airport.alias);
    await clearToken();
    await clearPendingData(_airportClaimContextKey);
  }

  /// Registers with email and password via encrypted ECDH envelope.
  Future<Map<String, dynamic>> registerWithEmailPassword({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    try {
      final portal = _activePortal();
      final payload = await encryptPayloadForHost(
        {
          'name': name,
          'email': email,
          'password': password,
          'password_confirmation': passwordConfirmation,
        },
      );

      final response = await http
          .post(
            resolveEndpoint(portal.registerEndpoint),
            headers: _jsonHeaders(portal: portal, mobileClient: true),
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 30));

      final data = decodeJsonSafely(response.body);
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          data['success'] == true) {
        final token = data['token']?.toString();
        if (token != null && token.isNotEmpty) {
          await storeToken(token);
        }
        return {
          'success': true,
          'message': data['message'] ?? 'Account created successfully.',
          'token': token,
          'user': data['user'],
        };
      }
      debugPrint(
        "${data['message']?.toString() ?? 'Registration failed with status ${response.statusCode}.'}, Errors: ${data['errors']}",
      );
      return {
        'success': false,
        'message': data['message']?.toString() ??
            'Registration failed with status ${response.statusCode}.',
        'errors': data['errors'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Network error: $e'};
    }
  }
}
