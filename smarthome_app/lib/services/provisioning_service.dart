import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/device_config.dart';

class EspProvisioningService {
  Future<bool> connectEspToWifi({
    required String deviceCode,
    required String ssid,
    required String password,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('${DeviceConfig.espBaseUrl}/provision'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {'code': deviceCode, 'ssid': ssid, 'password': password},
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) return false;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return body['ok'] == true;
    } catch (_) {
      return false;
    }
  }
}
