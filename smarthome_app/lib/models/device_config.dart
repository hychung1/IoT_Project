class DeviceConfig {
  // Pairing happens while the phone is on the ESP32 setup AP.
  static const espBaseUrl = 'http://192.168.4.1';

  // Node-RED on the lab server owns MQTT, SQLite history, and relay commands.
  static const nodeRedBaseUrl = 'http://192.168.10.10:1880';
  static const telemetryPath = '/telemetry';
  static const relayPath = '/relay';

  static const deviceCode = 'SH-482910';
  static const fanGpio = 26;
  static const lightGpio = 25;
}
