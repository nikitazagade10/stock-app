/// Compile-time configuration.
///
/// Pass values with `--dart-define`, for example:
///
/// ```
/// flutter run \
///   --dart-define=FYERS_CLIENT_ID=SP12345-100 \
///   --dart-define=AUTH_BACKEND_BASE_URL=https://my-secure-backend.example.com
/// ```
///
/// No secret belongs in source control. Prefer [authBackendBaseUrl] (a server
/// that holds the FYERS app secret); [personalAppSecret] exists only for a
/// single-user personal build and is never used when a backend URL is set.
class AppConfig {
  const AppConfig._();

  /// FYERS API v3 host, as documented by FYERS.
  static const String fyersApiBaseUrl = 'https://api-t1.fyers.in';

  /// Official NSE cash-market symbol master (CSV).
  static const String nseSymbolMasterUrl =
      'https://public.fyers.in/sym_details/NSE_CM.csv';

  /// Values compiled in with `--dart-define`; the fallback when the user has
  /// not saved credentials in Settings.
  static const String _buildClientId =
      String.fromEnvironment('FYERS_CLIENT_ID');
  static const String _buildSecret = String.fromEnvironment('FYERS_APP_SECRET');

  /// Credentials the user saved in Settings, kept in the platform keystore.
  static String? _storedClientId;
  static String? _storedSecret;

  /// FYERS application id (for example `SP12345-100`).
  ///
  /// Settings wins over the build define, so the app can be configured on the
  /// device without rebuilding it.
  static String get fyersClientId => _storedClientId ?? _buildClientId;

  /// Deep-link scheme and host the app registers for the FYERS callback.
  ///
  /// Register this exact URI in the FYERS dashboard:
  /// `swingscanner://fyers-callback`
  static const String authDeepLinkScheme = 'swingscanner';
  static const String authDeepLinkHost = 'fyers-callback';
  static const String authDeepLinkUri =
      '$authDeepLinkScheme://$authDeepLinkHost';

  /// Redirect URL registered in the FYERS API dashboard.
  ///
  /// The build default is an HTTPS redirect so the browser can hand the auth
  /// code back after login. Register this exact value in the FYERS API dashboard.
  ///
  /// When the registered redirect is the app's deep link, the browser reopens the
  /// app directly after login. When it is an HTTPS URL, that page must forward the
  /// browser to [authDeepLinkUri] for the app to finish the login (see the README).
  static const String fyersRedirectUrl = String.fromEnvironment(
    'FYERS_REDIRECT_URL',
    defaultValue: 'https://trade.fyers.in/api-login/redirect-uri/index.html',
  );

  /// True when the registered redirect is the app's own deep link.
  /// Only then does the browser hand the auth code straight back to the app after
  /// login. HTTPS redirects must forward the browser to [authDeepLinkUri].
  static bool get redirectIsDeepLink {
    final String value = fyersRedirectUrl.trim().toLowerCase();
    return value.startsWith('$authDeepLinkScheme://');
  }

  /// Base URL of a small server that exchanges an auth code for an access
  /// token. The server keeps `app_id:app_secret` (sha-256 hashed) out of the
  /// app binary.
  static const String authBackendBaseUrl =
      String.fromEnvironment('AUTH_BACKEND_BASE_URL');

  /// The FYERS Secret ID used to hash `app_id:secret` in personal mode.
  ///
  /// Comes from Settings (keystore) or, failing that, `FYERS_APP_SECRET` from
  /// the build. A secret in a distributed binary is not safe; use
  /// [authBackendBaseUrl] for anything you hand to someone else.
  static String get personalAppSecret => _storedSecret ?? _buildSecret;

  /// True when the app id came from Settings rather than the build defines.
  static bool get clientIdFromSettings => _storedClientId != null;

  /// True when the Secret ID came from Settings rather than the build defines.
  static bool get secretFromSettings => _storedSecret != null;

  /// Applies credentials loaded from (or saved to) the keystore. Passing null
  /// for a value falls back to the build define.
  static void applyStoredCredentials({String? clientId, String? secret}) {
    _storedClientId = _clean(clientId);
    _storedSecret = _clean(secret);
  }

  static String? _clean(String? value) {
    final String trimmed = (value ?? '').trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Benchmarks for the market trend filter and relative strength.
  static const String niftySymbol = 'NSE:NIFTY50-INDEX';
  static const String niftyDisplayName = 'Nifty 50';

  /// Per-symbol candle history kept in the local cache.
  static const int historyDays = 400;

  /// Calendar days of hourly history fetched for the 1H confirmation.
  static const int hourlyHistoryDays = 60;

  static bool get hasClientId => fyersClientId.isNotEmpty;

  static bool get usesBackendAuth => authBackendBaseUrl.isNotEmpty;

  static bool get hasPersonalSecret => personalAppSecret.isNotEmpty;

  /// True when the app can perform the token exchange at all.
  static bool get canAuthenticate =>
      hasClientId && (usesBackendAuth || hasPersonalSecret);
}
