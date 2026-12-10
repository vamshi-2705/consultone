import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Centralized runtime configuration for API URLs and optional build-time keys.
///
/// Override at run/build time with:
/// `flutter run --dart-define=API_BASE_URL=http://192.168.x.x:5000`
class AppConfig {
  static const String _envBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  /// Optional publishable Razorpay Key ID override.
  /// When empty, the app uses the `key_id` returned by `POST /payment`.
  static const String razorpayKeyId = String.fromEnvironment(
    'RAZORPAY_KEY_ID',
    defaultValue: '',
  );

  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl.endsWith('/')
          ? _envBaseUrl.substring(0, _envBaseUrl.length - 1)
          : _envBaseUrl;
    }
    if (kIsWeb) return 'http://localhost:5000';
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Android emulator routes 10.0.2.2 to the host computer's localhost.
      return 'http://10.0.2.2:5000';
    }
    return 'http://localhost:5000';
  }
}
