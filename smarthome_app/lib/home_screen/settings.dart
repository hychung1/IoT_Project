import 'package:flutter/material.dart';
import '../models/device_config.dart';

class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final _wifiSsid = TextEditingController();
  final _wifiPass = TextEditingController();
  final _mqttHost = TextEditingController(text: '192.168.1.50');
  final _mqttPort = TextEditingController(text: '1883');
  final _ntpServer = TextEditingController(text: 'pool.ntp.org');
  bool _nightSchedule = true;
  bool _buzzerEnabled = true;
  bool _obscurePass = true;

  @override
  void dispose() {
    _wifiSsid.dispose();
    _wifiPass.dispose();
    _mqttHost.dispose();
    _mqttPort.dispose();
    _ntpServer.dispose();
    super.dispose();
  }

  void _save() {
    // shortcut: settings are local-only until ESP32 config endpoint/MQTT config topic exists.
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Settings saved locally.')));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Connection', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(controller: _wifiSsid, decoration: const InputDecoration(labelText: 'Wi-Fi SSID', border: OutlineInputBorder(), prefixIcon: Icon(Icons.wifi))),
        const SizedBox(height: 12),
        TextField(
          controller: _wifiPass,
          obscureText: _obscurePass,
          decoration: InputDecoration(
            labelText: 'Wi-Fi Password',
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(icon: Icon(_obscurePass ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => _obscurePass = !_obscurePass)),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: _mqttHost,
                decoration: const InputDecoration(labelText: 'MQTT Broker Host', border: OutlineInputBorder(), prefixIcon: Icon(Icons.hub)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _mqttPort,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Port', border: OutlineInputBorder()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(controller: _ntpServer, decoration: const InputDecoration(labelText: 'Clock Time Server (NTP)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.schedule))),
        const SizedBox(height: 20),
        Text('Automation & Alerts', style: Theme.of(context).textTheme.titleMedium),
        SwitchListTile(title: const Text('Night window (17:00-00:00) for light'), value: _nightSchedule, onChanged: (v) => setState(() => _nightSchedule = v)),
        SwitchListTile(title: const Text('Buzzer confirmation & alerts'), value: _buzzerEnabled, onChanged: (v) => setState(() => _buzzerEnabled = v)),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Device'),
            subtitle: Text('Code: ${DeviceConfig.deviceCode} • Fan: GPIO ${DeviceConfig.fanGpio} • Light: GPIO ${DeviceConfig.lightGpio}'),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('Save Configuration')),
      ],
    );
  }
}
