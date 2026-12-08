import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'token_store.dart';

/// A user-facing authentication problem.
class FyersAuthException implements Exception {
  FyersAuthException(this.message, {this.missingConfiguration = false});

  final String message;
  final bool missingConfiguration;

  @override
  String toString() => message;
}

enum AuthMethod {
  /// The auth code is exchanged by a server that holds the app secret.
  backend,

  /// Personal single-user build only: the app hashes a locally supplied secret.
  personalDirect,

  /// No exchange is configured.
  unavailable,
}

/// FYERS OAuth: builds the login URL and exchanges the returned auth code.
///
/// The app secret never ships in a distributed binary. In [AuthMethod.backend]
/// mode only the auth code is sent to your own endpoint, which returns
/// `{"access_token": "<token>"}`.
class FyersAuthService {
  FyersAuthService({required TokenStore tokenStore, http.Client? client})
      : _tokenStore = tokenStore,
        _client = client ?? http.Client();

  final TokenStore _tokenStore;
  final http.Client _client;

  AuthMethod get method {
    if (AppConfig.canAuthenticate) {
      return AppConfig.usesBackendAuth
          ? AuthMethod.backend
          : AuthMethod.personalDirect;
    }
    return AuthMethod.unavailable;
  }

  static String newState() {
    final Random random = Random.secure();
    final List<int> bytes =
        List<int>.generate(16, (_) => random.nextInt(256), growable: false);
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Login URL that the user opens in a browser.
  ///
  /// [redirectUrl] must exactly match the FYERS app configuration.
  String buildLoginUrl({required String state, String? redirectUrl}) {
    if (!AppConfig.hasClientId) {
      throw FyersAuthException(
        'FYERS_CLIENT_ID is not configured. Pass it with --dart-define.',
        missingConfiguration: true,
      );
    }
    final Uri uri = Uri.parse(
      '${AppConfig.fyersApiBaseUrl}/api/v3/generate-authcode',
    ).replace(queryParameters: <String, String>{
      'client_id': AppConfig.fyersClientId,
      'redirect_uri': redirectUrl ?? AppConfig.fyersRedirectUrl,
      'response_type': 'code',
      'state': state,
    });
    return uri.toString();
  }

  /// Extracts `auth_code` and `state` from a pasted redirect URL, or from a
  /// bare auth code.
  static ({String code, String? state}) parseRedirect(String input) {
    final String trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw FyersAuthException('Paste the redirect URL or the auth code.');
    }
    if (trimmed.contains('auth_code=') || trimmed.contains('?')) {
      final Uri? uri = Uri.tryParse(trimmed);
      final Map<String, String>? params = uri == null
          ? null
          : (uri.queryParameters.isEmpty
              ? Uri.splitQueryString(trimmed)
              : uri.queryParameters);
      final String? code = params?['auth_code'] ?? params?['code'];
      if (code == null || code.isEmpty) {
        throw FyersAuthException(
            'That URL does not contain an auth_code parameter.');
      }
      return (code: code, state: params?['state']);
    }
    return (code: trimmed, state: null);
  }

  /// Exchanges an auth code for an access token and stores it securely.
  Future<String> exchangeCode({
    required String authCode,
    String? returnedState,
    String? expectedState,
  }) async {
    if (expectedState != null &&
        returnedState != null &&
        returnedState != expectedState) {
      throw FyersAuthException(
          'The login response state does not match this request. Start the login again.');
    }
    if (!AppConfig.canAuthenticate) {
      throw FyersAuthException(
        'Auth exchange is not configured. Set AUTH_BACKEND_BASE_URL (recommended) '
        'or, for a personal build only, FYERS_APP_SECRET.',
        missingConfiguration: true,
      );
    }

    final Uri endpoint;
    final Map<String, String> headers = <String, String>{
      'Content-Type': 'application/json',
    };
    final Map<String, dynamic> body;

    if (AppConfig.usesBackendAuth) {
      endpoint = Uri.parse(
          '${AppConfig.authBackendBaseUrl.replaceAll(RegExp(r'/+$'), '')}/fyers/exchange');
      body = <String, dynamic>{'auth_code': authCode};
    } else {
      endpoint =
          Uri.parse('${AppConfig.fyersApiBaseUrl}/api/v3/validate-authcode');
      final String digest = sha256
          .convert(utf8.encode(
              '${AppConfig.fyersClientId}:${AppConfig.personalAppSecret}'))
          .toString();
      body = <String, dynamic>{
        'grant_type': 'authorization_code',
        'appIdHash': digest,
        'code': authCode,
      };
    }

    http.Response response;
    try {
      response = await _client
          .post(endpoint, headers: headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw FyersAuthException('The token exchange timed out. Try again.');
    } catch (error) {
      throw FyersAuthException('Could not reach the token exchange: $error');
    }

    final dynamic decoded = _decode(response.body);
    final String? token = decoded is Map ? _findToken(decoded) : null;
    if (response.statusCode != 200 || token == null) {
      final String detail = decoded is Map
          ? '${decoded['message'] ?? decoded['error'] ?? decoded['detail'] ?? ''}'
          : '';
      throw FyersAuthException(
        'Token exchange failed (HTTP ${response.statusCode}). '
        '${detail.isEmpty ? 'Check the app id, redirect URL and the auth code.' : detail}',
      );
    }
    await _tokenStore.save(token, clientId: AppConfig.fyersClientId);
    return token;
  }

  Future<String?> storedToken() => _tokenStore.read();

  Future<void> signOut() => _tokenStore.clear();

  static String? _findToken(Map<dynamic, dynamic> map) {
    for (final String key in <String>['access_token', 'accessToken', 'token']) {
      final dynamic value = map[key];
      if (value is String && value.isNotEmpty) return value;
    }
    final dynamic nested = map['data'];
    if (nested is Map) return _findToken(nested);
    return null;
  }

  static dynamic _decode(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }
}
