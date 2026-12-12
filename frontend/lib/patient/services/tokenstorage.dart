import 'dart:developer' as developer;
import 'package:frontend/patient/services/session_store.dart';

class TokenStorage {
  static final PlatformSessionStore _storage = PlatformSessionStore();
  static const _tokenKey = 'auth_token';
  static const _roleKey = 'user_role';
  static const _isDemoKey = 'is_demo';
  static const _readNotificationsKey = 'read_notifications';

  static Future<void> saveToken(String token) async {
    if (token.isEmpty) {
      await deleteToken();
      return;
    }

    // Directly write the token. Deleting then delaying caused race conditions
    // where reads could happen between delete and write (buffering symptom).
    await _storage.write(_tokenKey, token);
    developer.log('TokenStorage: saved token (length=${token.length})', name: 'TokenStorage');
  }

  static Future<void> saveUserRole(String? role) async {
    if (role == null || role.isEmpty) {
      await _storage.delete(_roleKey);
      developer.log('TokenStorage: saved user role -> deleted (null/empty)', name: 'TokenStorage');
      return;
    }
    await _storage.write(_roleKey, role);
    developer.log('TokenStorage: saved user role -> $role', name: 'TokenStorage');
  }

  static Future<String?> getToken() async {
    final t = await _storage.read(_tokenKey);
    developer.log('TokenStorage: read token ${t == null ? "null" : "(present)"}', name: 'TokenStorage');
    return t;
  }

  static Future<String?> getUserRole() async {
    final r = await _storage.read(_roleKey);
    developer.log('TokenStorage: read user role ${r == null ? "null" : r}', name: 'TokenStorage');
    return r;
  }

  static Future<void> saveIsDemo(bool isDemo) async {
    await _storage.write(_isDemoKey, isDemo ? 'true' : 'false');
  }

  static Future<bool> getIsDemo() async {
    try {
      final v = await _storage.read(_isDemoKey);
      return v == 'true';
    } catch (_) {
      return false;
    }
  }

  static Future<void> deleteToken() async {
    await _storage.delete(_tokenKey);
    developer.log('TokenStorage: deleted token', name: 'TokenStorage');
  }

  static Future<List<String>> getReadNotificationIds() async {
    final str = await _storage.read(_readNotificationsKey);
    if (str == null || str.isEmpty) return [];
    return str.split(',').where((s) => s.isNotEmpty).toList();
  }

  static Future<void> saveReadNotificationIds(List<String> ids) async {
    final str = ids.join(',');
    await _storage.write(_readNotificationsKey, str);
  }

  static Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}
