import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores the FYERS access token in the platform keystore / keychain.
///
/// FYERS access tokens expire daily at 06:30 IST, so the saved timestamp is
/// compared with the next 06:30 IST boundary instead of trusting the token.
class TokenStore {
  TokenStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;
  static const String _tokenKey = 'fyers_access_token';
  static const String _createdKey = 'fyers_access_token_created_at';
  static const String _clientKey = 'fyers_access_token_client_id';

  Future<void> save(String token, {required String clientId}) async {
    await _storage.write(key: _tokenKey, value: token);
    await _storage.write(
      key: _createdKey,
      value: DateTime.now().toUtc().toIso8601String(),
    );
    await _storage.write(key: _clientKey, value: clientId);
  }

  /// Returns a usable token, or null when there is none, it is expired, or the
  /// platform keystore is unavailable.
  Future<String?> read() async {
    try {
      final String? token = await _storage.read(key: _tokenKey);
      if (token == null || token.isEmpty) return null;
      final String? createdRaw = await _storage.read(key: _createdKey);
      final String? clientId = await _storage.read(key: _clientKey);
      if (createdRaw == null || clientId != _expectedClientId) {
        await clear();
        return null;
      }
      final DateTime? created = DateTime.tryParse(createdRaw);
      if (created == null ||
          !DateTime.now().toUtc().isBefore(expiryAfter(created))) {
        await clear();
        return null;
      }
      return token;
    } catch (_) {
      return null; // no keystore (rare): behave as signed out
    }
  }

  Future<void> clear() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _createdKey);
    await _storage.delete(key: _clientKey);
  }

  /// Set by the app so a token issued for one FYERS app is never reused by
  /// another build.
  static String _expectedClientId =
      const String.fromEnvironment('FYERS_CLIENT_ID');

  static set expectedClientId(String value) => _expectedClientId = value;

  /// The next 06:30 IST after [createdAt], expressed in UTC.
  static DateTime expiryAfter(DateTime createdAt) {
    final DateTime ist =
        createdAt.toUtc().add(const Duration(hours: 5, minutes: 30));
    DateTime boundary = DateTime.utc(ist.year, ist.month, ist.day, 6, 30);
    if (!boundary.isAfter(ist)) {
      boundary = boundary.add(const Duration(days: 1));
    }
    return boundary.subtract(const Duration(hours: 5, minutes: 30));
  }

  static Map<String, dynamic> decodeJwtPayload(String token) {
    try {
      final List<String> parts = token.split('.');
      if (parts.length < 2) return <String, dynamic>{};
      final String payload = base64Url.normalize(parts[1]);
      final dynamic decoded =
          jsonDecode(utf8.decode(base64Url.decode(payload)));
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }
}
