import 'package:flutter_test/flutter_test.dart';
import 'package:swing_scanner/services/deep_link_service.dart';

void main() {
  group('AuthCallback.tryParse', () {
    test('reads auth_code and state from the app deep link', () {
      final AuthCallback? callback = AuthCallback.tryParse(
        Uri.parse(
            'swingscanner://fyers-callback?auth_code=eyJhbGci&state=abc123'),
      );
      expect(callback, isNotNull);
      expect(callback!.code, 'eyJhbGci');
      expect(callback.state, 'abc123');
      expect(callback.error, isNull);
      expect(callback.isSuccess, isTrue);
    });

    test('ignores links for other schemes and hosts', () {
      expect(
          AuthCallback.tryParse(
              Uri.parse('https://fyers.in/callback?auth_code=x')),
          isNull);
      expect(
          AuthCallback.tryParse(
              Uri.parse('otherapp://fyers-callback?auth_code=x')),
          isNull);
      expect(
          AuthCallback.tryParse(Uri.parse('swingscanner://other?auth_code=x')),
          isNull);
    });

    test('treats a link without a code as unsuccessful', () {
      final AuthCallback? callback = AuthCallback.tryParse(
          Uri.parse('swingscanner://fyers-callback?state=abc'));
      expect(callback, isNotNull);
      expect(callback!.isSuccess, isFalse);
      expect(callback.error, isNull);
    });

    test('surfaces an OAuth error returned by FYERS', () {
      final AuthCallback? callback = AuthCallback.tryParse(Uri.parse(
        'swingscanner://fyers-callback?error=access_denied&error_description=User%20cancelled',
      ));
      expect(callback, isNotNull);
      expect(callback!.isSuccess, isFalse);
      expect(callback.error, 'access_denied');
    });

    test('accepts a percentage-encoded auth code', () {
      final AuthCallback? callback = AuthCallback.tryParse(
        Uri.parse(
            'swingscanner://fyers-callback?auth_code=abc%2Bdef%3D&state=s'),
      );
      expect(callback!.code, 'abc+def=');
    });
  });
}
