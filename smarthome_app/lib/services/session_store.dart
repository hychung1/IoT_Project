import 'package:shared_preferences/shared_preferences.dart';

class DeviceSession {
  final String ip;
  final String code;

  const DeviceSession({required this.ip, required this.code});
}

class SessionStore {
  static const _ipKey = 'device_ip';
  static const _codeKey = 'device_code';

  static Future<DeviceSession?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final ip = prefs.getString(_ipKey);
    final code = prefs.getString(_codeKey);
    if (ip == null || ip.isEmpty || code == null || code.isEmpty) return null;
    return DeviceSession(ip: ip, code: code);
  }

  static Future<void> save(DeviceSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ipKey, session.ip);
    await prefs.setString(_codeKey, session.code);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_ipKey);
    await prefs.remove(_codeKey);
  }
}
