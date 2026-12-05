import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/device_config.dart';
import '../models/telemetry_log.dart';

class NodeRedApiService {
  final http.Client _client;

  NodeRedApiService({http.Client? client}) : _client = client ?? http.Client();

  Future<List<TelemetryLog>> fetchTelemetry(String range) async {
    final uri = Uri.parse(
      '${DeviceConfig.nodeRedBaseUrl}${DeviceConfig.telemetryPath}'
      '?range=${Uri.encodeComponent(range.toLowerCase())}',
    );
    final res = await _client.get(uri).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw Exception('Telemetry HTTP ${res.statusCode}');

    final decoded = jsonDecode(res.body);
    final rows = decoded is List ? decoded : decoded['rows'];
    if (rows is! List) throw const FormatException('Telemetry response is not a list');
    return rows
        .whereType<Map<String, dynamic>>()
        .map(TelemetryLog.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>?> fetchLatestTelemetry() async {
    final res = await _client
        .get(Uri.parse(
          '${DeviceConfig.nodeRedBaseUrl}${DeviceConfig.latestPath}',
        ))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final decoded = jsonDecode(res.body);
    final row = decoded is List ? (decoded.isEmpty ? null : decoded.first) : decoded;
    return row is Map<String, dynamic> ? row : null;
  }

  /// true = accepted, false = rejected, null = no answer (state unknown).
  Future<bool?> sendRelayCommand({
    required String device,
    required bool state,
    required bool override,
    int timerSec = 0,
  }) async {
    try {
      final res = await _client
          .post(
            Uri.parse('${DeviceConfig.nodeRedBaseUrl}${DeviceConfig.relayPath}'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'device': device,
              'state': state,
              'override': override,
              'timerSec': timerSec,
            }),
          )
          .timeout(const Duration(seconds: 10));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return null;
    }
  }
}
