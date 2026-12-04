import 'package:flutter/material.dart';

import '../models/device_config.dart';
import '../login_screen/login_screen.dart';
import '../services/provisioning_service.dart';
import '../services/session_store.dart';

class SettingsTab extends StatefulWidget {
  final String deviceIp;
  final String deviceCode;

  const SettingsTab({super.key, required this.deviceIp, required this.deviceCode});

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  final _mqttHost = TextEditingController(text: '192.168.10.10');
  final _mqttPort = TextEditingController(text: '1883');
  final _ntpServer = TextEditingController(text: 'pool.ntp.org');
  final _provision = EspProvisioningService();
  bool _saving = false;

  @override
  void dispose() {
    _mqttHost.dispose();
    _mqttPort.dispose();
    _ntpServer.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final port = int.tryParse(_mqttPort.text.trim()) ?? 0;
    if (port < 1 || port > 65535) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('MQTT port must be 1-65535.')));
      return;
    }
    setState(() => _saving = true);
    final ok = await _provision.updateConfig(
      deviceIp: widget.deviceIp,
      deviceCode: widget.deviceCode,
      mqttHost: _mqttHost.text.trim(),
      mqttPort: port,
      ntpServer: _ntpServer.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? 'Device settings saved.' : 'Could not reach ESP32 at ${widget.deviceIp}.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Device settings', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text('MQTT stays off until you save a broker here.', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                TextField(
                  controller: _mqttHost,
                  enabled: !_saving,
                  decoration: const InputDecoration(labelText: 'MQTT broker', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _mqttPort,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'MQTT port', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _ntpServer,
                  enabled: !_saving,
                  decoration: const InputDecoration(labelText: 'NTP server', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save to ESP32'),
                ),
              ],
            ),
          ),
        ),
        const ListTile(
          leading: Icon(Icons.dns_outlined),
          title: Text('Node-RED / SQLite API'),
          subtitle: Text(DeviceConfig.nodeRedBaseUrl),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.wifi_protected_setup),
          title: const Text('Change Wi-Fi / re-pair'),
          subtitle: const Text('Hold the indoor button on the ESP32 for 3 seconds to restart its setup AP.'),
          onTap: () async {
            await SessionStore.clear();
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginScreen()),
              (_) => false,
            );
          },
        ),
        const ListTile(
          leading: Icon(Icons.memory),
          title: Text('Relay pins'),
          subtitle: Text('Fan GPIO ${DeviceConfig.fanGpio}  •  Light GPIO ${DeviceConfig.lightGpio}'),
        ),
      ],
    );
  }
}
