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
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (body['ok'] != true) return null;
      return body['ip']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<bool> updateConfig({
    required String deviceIp,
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
              'code': DeviceConfig.deviceCode,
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
