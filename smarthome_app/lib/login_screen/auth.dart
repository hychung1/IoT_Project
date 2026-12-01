import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/device_config.dart';

class DeviceAuthService {
  Future<bool> verifyDeviceCode(String code) async {
    try {
      final res = await http
          .post(
            Uri.parse('${DeviceConfig.espBaseUrl}/pair'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {'code': code.trim()},
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return false;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return body['ok'] == true;
    } catch (_) {
      return false;
    }
  }
}
