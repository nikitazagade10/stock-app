import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';

/// Stores the FYERS app id and Secret ID that the user types in Settings.
///
/// The values live in the platform keystore / keychain (the same mechanism as
/// the access token), so the secret is never compiled into the APK and never
/// lands in shared preferences. Personal single-user use only: a secret on a
/// device the user controls cannot protect a distributed app.
class CredentialStore {
  CredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  static const String _clientKey = 'fyers_app_id';
  static const String _secretKey = 'fyers_app_secret';

  static final RegExp _clientIdPattern = RegExp(r'^[A-Za-z0-9]+-\d+$');

  /// Problems with what the user typed; empty when both values are usable.
  static List<String> validate({
    required String clientId,
    required String secret,
  }) {
    final List<String> errors = <String>[];
    final String id = clientId.trim();
    final String key = secret.trim();

    if (id.isEmpty) {
      errors.add('Enter the FYERS app id (for example SP12345-100).');
    } else if (id.contains(RegExp(r'\s'))) {
      errors.add('The app id must not contain spaces.');
    } else if (!_clientIdPattern.hasMatch(id)) {
      errors.add('The app id should look like SP12345-100.');
    }

    if (key.isEmpty) {
      errors.add('Enter the FYERS Secret ID.');
    } else if (key.contains(RegExp(r'\s'))) {
      errors.add('The Secret ID must not contain spaces.');
    }
    return errors;
  }

  /// Reads saved values into [AppConfig]. Safe when no keystore is available.
  Future<void> load() async {
    String? clientId;
    String? secret;
    try {
      clientId = await _storage.read(key: _clientKey);
      secret = await _storage.read(key: _secretKey);
    } catch (_) {
      clientId = null;
      secret = null;
    }
    AppConfig.applyStoredCredentials(clientId: clientId, secret: secret);
  }

  Future<void> save({required String clientId, required String secret}) async {
    await _storage.write(key: _clientKey, value: clientId.trim());
    await _storage.write(key: _secretKey, value: secret.trim());
    AppConfig.applyStoredCredentials(clientId: clientId, secret: secret);
  }

  Future<void> clear() async {
    await _storage.delete(key: _clientKey);
    await _storage.delete(key: _secretKey);
    AppConfig.applyStoredCredentials(clientId: null, secret: null);
  }
}
