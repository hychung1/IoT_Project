import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smarthome_app/login_screen/auth.dart';
import 'package:smarthome_app/services/provisioning_service.dart';
import 'package:smarthome_app/services/session_store.dart';
import 'package:smarthome_app/services/sqlite_api_service.dart';

void main() {
  test('pair accepts ok:true and rejects 401', () async {
    final client = MockClient((req) async {
      expect(req.url.path, '/pair');
      expect(req.body, contains('code=SH-482910'));
      return Response('{"ok":true}', 200);
    });
    expect(await DeviceAuthService(client: client).verifyDeviceCode('SH-482910'), isTrue);

    final denied = MockClient((_) async => Response('{"ok":false}', 401));
    expect(await DeviceAuthService(client: denied).verifyDeviceCode('bad'), isFalse);
  });

  test('provision returns the LAN IP and ignores failed joins', () async {
    final ok = MockClient((req) async {
      if (req.url.path == '/done') return Response('{"ok":true}', 200);
      expect(req.url.path, '/provision');
      return Response('{"ok":true,"beep":true,"ip":"192.168.10.23"}', 200);
    });
    final service = EspProvisioningService(client: ok);
    expect(await service.connectEspToWifi(deviceCode: 'SH-482910', ssid: 'lab', password: 'p&ss'), '192.168.10.23');

    final bad = MockClient((_) async => Response('{"ok":false}', 500));
    expect(
      await EspProvisioningService(client: bad)
          .connectEspToWifi(deviceCode: 'SH-482910', ssid: 'lab', password: 'wrong'),
      isNull,
    );
  });

  test('provision falls back to /status when the success reply is lost', () async {
    final client = MockClient((req) async {
      if (req.url.path == '/provision') throw ClientException('connection closed');
      if (req.url.path == '/done') return Response('{"ok":true}', 200);
      expect(req.url.path, '/status');
      return Response('{"ok":true,"connected":true,"ip":"192.168.10.23"}', 200);
    });
    final service = EspProvisioningService(client: client);
    expect(await service.connectEspToWifi(deviceCode: 'SH-482910', ssid: 'lab', password: 'pass'), '192.168.10.23');
  });

  test('session persists device ip and code across restarts', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await SessionStore.load(), isNull);

    await SessionStore.save(const DeviceSession(ip: '192.168.10.23', code: 'SH-123456'));
    final restored = await SessionStore.load();
    expect(restored?.ip, '192.168.10.23');
    expect(restored?.code, 'SH-123456');

    await SessionStore.clear();
    expect(await SessionStore.load(), isNull);
  });

  test('telemetry parses SQLite-style rows', () async {
    final client = MockClient((req) async {
      expect(req.url.path, '/telemetry');
      expect(req.url.queryParameters['range'], 'daily');
      return Response(
        jsonEncode([
          {
            'recorded_at': '2026-11-28 16:24:57',
            'temperature': 29.5,
            'humidity': 68.0,
            'relay_fan': 1,
            'relay_light': 0,
          }
        ]),
        200,
      );
    });
    final logs = await NodeRedApiService(client: client).fetchTelemetry('Daily');
    expect(logs, hasLength(1));
    expect(logs.first.temperature, 29.5);
    expect(logs.first.time.year, 2026);
  });

  test('latest telemetry parses the single-row response', () async {
    final client = MockClient((req) async {
      expect(req.url.path, '/latest');
      return Response(
        jsonEncode([
          {'temp': 31.2, 'hum': 55.0, 'ldr': 812, 'motion': 1}
        ]),
        200,
      );
    });
    final row = await NodeRedApiService(client: client).fetchLatestTelemetry();
    expect(row?['temp'], 31.2);
    expect(row?['ldr'], 812);
    expect(row?['motion'], 1);
  });

  test('relay command matches the firmware MQTT payload', () async {
    final client = MockClient((req) async {
      expect(req.url.path, '/relay');
      expect(jsonDecode(req.body), {
        'device': 'fan',
        'state': true,
        'override': true,
        'timerSec': 300,
      });
      return Response('{"ok":true}', 200);
    });
    final ok = await NodeRedApiService(client: client)
        .sendRelayCommand(device: 'fan', state: true, override: true, timerSec: 300);
    expect(ok, isTrue);
  });

  test('relay reports rejection vs unknown state', () async {
    final rejected = MockClient((_) async => Response('{"ok":false}', 500));
    expect(
      await NodeRedApiService(client: rejected).sendRelayCommand(device: 'fan', state: true, override: true),
      isFalse,
    );

    final lost = MockClient((_) async => throw ClientException('timeout'));
    expect(
      await NodeRedApiService(client: lost).sendRelayCommand(device: 'fan', state: true, override: true),
      isNull,
    );
  });
}
