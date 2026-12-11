import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class FirebaseService {
  static final ApiService _api = ApiService();

  /// Registers the patient's FCM token with the backend when Firebase is available.
  static Future<void> saveFCMTokentobackend() async {
    try {
      final token = await TokenStorage.getToken();
      if (token == null || token.isEmpty) return;

      final fcmToken = await FirebaseMessaging.instance
          .getToken()
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
      if (fcmToken == null || fcmToken.isEmpty) return;

      await _api
          .post('/patient/fcm', {'fcmToken': fcmToken}, token: token)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Fail silently if Firebase is not configured on this device/project yet.
    }
  }
}
