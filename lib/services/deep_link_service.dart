import 'package:app_links/app_links.dart';

import '../config/app_config.dart';

/// Auth result carried by the `swingscanner://fyers-callback` deep link.
///
/// FYERS appends `auth_code` and `state` to the registered redirect URL. The
/// parser also accepts `code` (some integrations rewrite it) and an OAuth-style
/// `error` / `error_description` pair.
class AuthCallback {
  const AuthCallback({this.code, this.state, this.error});

  final String? code;
  final String? state;
  final String? error;

  bool get isSuccess =>
      error == null && code != null && code!.trim().isNotEmpty;

  /// Returns null when [uri] is not this app's FYERS callback.
  static AuthCallback? tryParse(Uri uri) {
    if (uri.scheme.toLowerCase() != AppConfig.authDeepLinkScheme) return null;
    if (uri.host.toLowerCase() != AppConfig.authDeepLinkHost) return null;

    final Map<String, String> params = uri.queryParameters;
    String? read(String key) {
      final String? value = params[key] ?? params[key.toLowerCase()];
      if (value == null) return null;
      final String trimmed = Uri.decodeComponent(value).trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final String? error = read('error') ??
        read('error_description') ??
        (read('status')?.toLowerCase() == 'error'
            ? read('message') ?? 'Unknown error'
            : null);

    return AuthCallback(
      code: read('auth_code') ?? read('code'),
      state: read('state'),
      error: error,
    );
  }
}

/// Receives links that open this app.
///
/// `app_links` delivers both the cold-start link and every later link on the
/// same stream, so a single subscription covers "app was killed" and "app was
/// in the background". Only the FYERS callback host is acted on.
class DeepLinkService {
  DeepLinkService({AppLinks? appLinks}) : _appLinks = appLinks ?? AppLinks();

  final AppLinks _appLinks;

  /// Call before `runApp` so a link that launched the app is not missed.
  Stream<Uri> start() => _appLinks.uriLinkStream;
}
