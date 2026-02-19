import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';

class AuthService {
  final ApiService _api = ApiService();

  /// Returns null on success, or error message string on failure
  Future<String?> login({required String email, required String password, required bool isDoctor}) async {
    try {
      final endpoint = isDoctor ? '/doctor/login' : '/patient/login';
      final res = await _api.post(endpoint, {'email': email, 'password': password});
      final token = res['token'] as String?;
      // save role if provided
      if (res.containsKey('role')) {
        await TokenStorage.saveUserRole(res['role'] as String?);
      } else if (res.containsKey('user') && res['user'] is Map && (res['user'] as Map).containsKey('role')) {
        await TokenStorage.saveUserRole((res['user'] as Map)['role'] as String?);
      }
      if (token != null && token.isNotEmpty) {
        await TokenStorage.saveToken(token);
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  /// signUp returns null on success, or error message on failure
  Future<String?> signUp({required Map<String, dynamic> data, required bool isDoctor}) async {
    try {
      final endpoint = isDoctor ? '/doctor/signup' : '/patient/signup';
      final res = await _api.post(endpoint, data);
      // For patient signup backend returns token
      if (!isDoctor) {
        // save role if provided
        if (res.containsKey('role')) {
          await TokenStorage.saveUserRole(res['role'] as String?);
        } else if (res.containsKey('user') && res['user'] is Map && (res['user'] as Map).containsKey('role')) {
          await TokenStorage.saveUserRole((res['user'] as Map)['role'] as String?);
        }

        final token = res['token'] as String?;
        if (token != null && token.isNotEmpty) {
          await TokenStorage.saveToken(token);
        }
      }
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> logout() async {
    await TokenStorage.deleteToken();
  }
}
