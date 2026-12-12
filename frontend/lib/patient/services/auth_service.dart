import 'package:frontend/patient/services/apiservice.dart';
import 'package:frontend/patient/services/tokenstorage.dart';
import 'dart:developer' as developer;

class AuthService {
  final ApiService _api = ApiService();

  /// Returns null on success, or error message string on failure.
  Future<String?> login({
    required String email,
    required String password,
    required bool isDoctor,
    String? roleOverride,
  }) async {
    try {
      final effectiveRole = roleOverride ?? (isDoctor ? 'doctor' : 'patient');
      final endpoint = effectiveRole == 'super_admin'
          ? '/super-admin/auth/login'
          : effectiveRole == 'doctor'
              ? '/doctor/signin'
              : effectiveRole == 'nurse'
                  ? '/nurse/login'
                  : effectiveRole == 'family'
                      ? '/family/auth/login'
                      : (effectiveRole == 'admin'
                          ? '/admin-api/login'
                          : '/patient/login');
      final res = await _api.post(endpoint, {
        'email': email.trim().toLowerCase(),
        'password': password,
      });
      final token = res['token'] as String?;
      developer.log('🔵 AuthService.login: endpoint=$endpoint, tokenPresent=${token != null}, resKeys=${res.keys.toList()}', name: 'AuthService');
      if (token == null || token.isEmpty) {
        return res['error']?.toString() ?? res['msg']?.toString() ?? 'Invalid credentials';
      }
      // save role if provided
      if (res.containsKey('role')) {
        await TokenStorage.saveUserRole(res['role'] as String?);
        developer.log('AuthService.login: saved role from res.role', name: 'AuthService');
      } else if (res.containsKey('user') && res['user'] is Map && (res['user'] as Map).containsKey('role')) {
        await TokenStorage.saveUserRole((res['user'] as Map)['role'] as String?);
        developer.log('AuthService.login: saved role from res.user.role', name: 'AuthService');
      }
      await TokenStorage.saveToken(token);
      await TokenStorage.saveIsDemo(res['isDemo'] == true);
      developer.log('✅ AuthService.login: token saved (length=${token.length})', name: 'AuthService');
      return null;
    } catch (e) {
      developer.log('❌ AuthService.login error: $e', name: 'AuthService');
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  /// signUp returns null on success, or error message on failure.
  Future<String?> signUp({
    required Map<String, dynamic> data,
    required bool isDoctor,
    String? roleOverride,
  }) async {
    try {
      final effectiveRole = roleOverride ?? (isDoctor ? 'doctor' : 'patient');
      final endpoint = effectiveRole == 'doctor'
          ? '/doctor/signup'
          : (effectiveRole == 'nurse' ? '/nurse/signup' : '/patient/signup');
      final payload = Map<String, dynamic>.from(data);
      if (payload['email'] is String) {
        payload['email'] = (payload['email'] as String).trim().toLowerCase();
      }
      final res = await _api.post(endpoint, payload);
      developer.log('AuthService.signUp: endpoint=$endpoint, resKeys=${res.keys.toList()}', name: 'AuthService');
      if (effectiveRole != 'doctor') {
        // save role if provided
        if (res.containsKey('role')) {
          await TokenStorage.saveUserRole(res['role'] as String?);
          developer.log('AuthService.signUp: saved role from res.role', name: 'AuthService');
        } else if (res.containsKey('user') && res['user'] is Map && (res['user'] as Map).containsKey('role')) {
          await TokenStorage.saveUserRole((res['user'] as Map)['role'] as String?);
          developer.log('AuthService.signUp: saved role from res.user.role', name: 'AuthService');
        }

        final token = res['token'] as String?;
        if (token == null || token.isEmpty) {
          return res['error']?.toString() ?? res['msg']?.toString() ?? 'Signup failed';
        }
        await TokenStorage.saveToken(token);
        await TokenStorage.saveIsDemo(res['isDemo'] == true);
        developer.log('AuthService.signUp: token saved (length=${token.length})', name: 'AuthService');
      }
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Exception: ', '');
    }
  }

  Future<void> logout() async {
    developer.log('🗑️ AuthService.logout: Clearing all authentication data', name: 'AuthService');
    await TokenStorage.deleteToken();
    await TokenStorage.saveUserRole(null);
    developer.log('✅ AuthService.logout: Token and role cleared', name: 'AuthService');
  }
}
