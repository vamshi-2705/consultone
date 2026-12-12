import 'package:web/web.dart' as web;

/// Per-tab browser session store using `window.sessionStorage`.
/// Keeps Patient, Family, Nurse, Doctor, Admin, and Super Admin sessions
/// isolated across tabs on the same origin while surviving tab refreshes.
class PlatformSessionStore {
  static const String _prefix = 'consultone_tab_session.';

  String _k(String key) => '$_prefix$key';

  Future<String?> read(String key) async {
    return web.window.sessionStorage.getItem(_k(key));
  }

  Future<void> write(String key, String value) async {
    web.window.sessionStorage.setItem(_k(key), value);
  }

  Future<void> delete(String key) async {
    web.window.sessionStorage.removeItem(_k(key));
  }

  Future<void> deleteAll() async {
    final storage = web.window.sessionStorage;
    final keysToRemove = <String>[];
    for (var i = 0; i < storage.length; i++) {
      final key = storage.key(i);
      if (key != null && key.startsWith(_prefix)) {
        keysToRemove.add(key);
      }
    }
    for (final key in keysToRemove) {
      storage.removeItem(key);
    }
  }
}
