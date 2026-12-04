import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/device_config.dart';

class EspProvisioningService {
  final http.Client _client;

  EspProvisioningService({http.Client? client}) : _client = client ?? http.Client();

  Future<String?> connectEspToWifi({
    required String deviceCode,
    required String ssid,
    required String password,
  }) async {
    try {
      final res = await _client
          .post(
            Uri.parse('${DeviceConfig.espBaseUrl}/provision'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {'code': deviceCode, 'ssid': ssid, 'password': password},
          )
          .timeout(const Duration(seconds: 20));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        if (body['ok'] == true) {
          final ip = body['ip']?.toString();
          if (ip != null && ip.isNotEmpty) return await _finish(ip);
        }
      }
      return null; // Definite rejection: wrong code, Wi-Fi join failed, etc.
    } catch (_) {
      // The reply may be lost while the ESP changes network; ask /status below.
    }
    final ip = await _fetchDeviceIp();
    if (ip == null) return null;
    return _finish(ip);
  }

  Future<String?> _fetchDeviceIp() async {
    try {
      final res = await _client
          .get(Uri.parse('${DeviceConfig.espBaseUrl}/status'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (body['connected'] != true) return null;
      return body['ip']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<String?> _finish(String ip) async {
    // Tell the ESP it can shut down its setup AP now that the app has the IP.
    try {
      await _client.post(Uri.parse('${DeviceConfig.espBaseUrl}/done')).timeout(const Duration(seconds: 3));
    } catch (_) {
      // Best effort: the AP also stops on reboot or when re-pairing.
    }
    return ip;
  }

  Future<bool> updateConfig({
    required String deviceIp,
    required String deviceCode,
    required String mqttHost,
    required int mqttPort,
    required String ntpServer,
  }) async {
    try {
      final res = await _client
          .post(
            Uri.parse('http://$deviceIp/config'),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: {
              'code': deviceCode,
              'mqtt_host': mqttHost,
              'mqtt_port': '$mqttPort',
              'ntp_srv': ntpServer,
            },
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return false;
      return (jsonDecode(res.body) as Map<String, dynamic>)['ok'] == true;
    } catch (_) {
      return false;
    }
  }
}
