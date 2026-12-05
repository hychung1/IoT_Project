import 'dart:async';

import 'package:flutter/material.dart';

import '../services/sqlite_api_service.dart';
import '../widgets/relay_control_card.dart';

class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key});

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  final _api = NodeRedApiService();

  bool _manualOverride = false;

  bool _fanOn = false;
  int _fanTimerMinutes = 0;
  int _fanRemainingSec = 0;

  bool _lightOn = false;
  int _lightTimerMinutes = 0;
  int _lightRemainingSec = 0;

  double? _temp;
  double? _humidity;
  int? _ldr;
  bool? _pir;

  bool _busy = false;
  Timer? _countdownTimer;
  Timer? _telemetryTimer;

  @override
  void initState() {
    super.initState();
    _loadLatestTelemetry();
    _telemetryTimer = Timer.periodic(
      const Duration(seconds: 5),
          (_) => _loadLatestTelemetry(),
    );
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _fanRemainingSec = _tick(_fanRemainingSec, () {
          _fanOn = false;
          _fanTimerMinutes = 0;
        });
        _lightRemainingSec = _tick(_lightRemainingSec, () {
          _lightOn = false;
          _lightTimerMinutes = 0;
        });
      });
    });
  }

  Future<void> _loadLatestTelemetry() async {
    try {
      final data = await _api.fetchLatestTelemetry();
      if (!mounted || data == null) return;
      setState(() {
        _temp = (data['temp'] as num?)?.toDouble();
        _humidity = (data['hum'] as num?)?.toDouble();
        _ldr = (data['ldr'] as num?)?.toInt();
        final motion = data['motion'];
        _pir = motion is bool ? motion : (motion is num ? motion != 0 : null);
      });
    } catch (_) {
      // Keep last known readings if polling fails.
    }
  }

  int _tick(int sec, VoidCallback onDone) {
    if (sec <= 0) return 0;
    if (sec == 1) {
      onDone();
      return 0;
    }
    return sec - 1;
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _telemetryTimer?.cancel();
    super.dispose();
  }

  Future<bool?> _send(
      String device, {
        required bool state,
        required bool override,
        int timerSec = 0,
      }) async {
    final result = await _api.sendRelayCommand(
      device: device,
      state: state,
      override: override,
      timerSec: timerSec,
    );
    if (!mounted) return result;
    if (result == false) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Node-RED rejected the command.')),
      );
    } else if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Node-RED did not answer.')),
      );
    }
    return result;
  }

  Future<void> _setGlobalOverride(bool value) async {
    if (_busy) return;
    final previous = _manualOverride;
    setState(() {
      _busy = true;
      _manualOverride = value;
    });

    final fanOk = await _send(
      'fan',
      state: _fanOn,
      override: value,
      timerSec: _fanRemainingSec,
    );
    final lightOk = await _send(
      'light',
      state: _lightOn,
      override: value,
      timerSec: _lightRemainingSec,
    );

    if ((fanOk == false || lightOk == false) && mounted) {
      setState(() => _manualOverride = previous);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setPower(String device, bool on) async {
    if (_busy) return;
    final previousOn = device == 'fan' ? _fanOn : _lightOn;
    final previousOverride = _manualOverride;
    setState(() {
      _busy = true;
      _manualOverride = true;
      if (device == 'fan') {
        _fanOn = on;
      } else {
        _lightOn = on;
      }
    });

    final ok = await _send(device, state: on, override: true);
    if (ok == false && mounted) {
      setState(() {
        _manualOverride = previousOverride;
        if (device == 'fan') {
          _fanOn = previousOn;
        } else {
          _lightOn = previousOn;
        }
      });
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setTimer(String device, int? mins) async {
    if (_busy) return;
    final m = mins ?? 0;
    final previousOn = device == 'fan' ? _fanOn : _lightOn;
    final previousOverride = _manualOverride;
    final previousMinutes =
    device == 'fan' ? _fanTimerMinutes : _lightTimerMinutes;
    final previousRemaining =
    device == 'fan' ? _fanRemainingSec : _lightRemainingSec;

    setState(() {
      _busy = true;
      if (m > 0) _manualOverride = true;
      if (device == 'fan') {
        _fanTimerMinutes = m;
        _fanRemainingSec = m * 60;
        if (m > 0) _fanOn = true;
      } else {
        _lightTimerMinutes = m;
        _lightRemainingSec = m * 60;
        if (m > 0) _lightOn = true;
      }
    });

    final ok = await _send(
      device,
      state: m > 0 ? true : previousOn,
      override: m > 0 ? true : previousOverride,
      timerSec: m * 60,
    );
    if (ok == false && mounted) {
      setState(() {
        _manualOverride = previousOverride;
        if (device == 'fan') {
          _fanTimerMinutes = previousMinutes;
          _fanRemainingSec = previousRemaining;
          _fanOn = previousOn;
        } else {
          _lightTimerMinutes = previousMinutes;
          _lightRemainingSec = previousRemaining;
          _lightOn = previousOn;
        }
      });
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _buildSensorTile({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, size: 22),
              const SizedBox(height: 6),
              Text(
                value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(label, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            _buildSensorTile(
              icon: Icons.thermostat_outlined,
              label: 'Temp',
              value: _temp != null ? '${_temp!.toStringAsFixed(1)}°C' : '--',
            ),
            const SizedBox(width: 8),
            _buildSensorTile(
              icon: Icons.water_drop_outlined,
              label: 'Humidity',
              value:
              _humidity != null ? '${_humidity!.toStringAsFixed(0)}%' : '--',
            ),
            const SizedBox(width: 8),
            _buildSensorTile(
              icon: Icons.wb_sunny_outlined,
              label: 'LDR',
              value: _ldr != null ? '$_ldr' : '--',
            ),
            const SizedBox(width: 8),
            _buildSensorTile(
              icon: Icons.sensors,
              label: 'PIR',
              value: _pir == null ? '--' : (_pir! ? 'Motion' : 'Clear'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: SwitchListTile(
            title: const Text('Manual Override'),
            value: _manualOverride,
            onChanged: _busy ? null : _setGlobalOverride,
          ),
        ),
        const SizedBox(height: 12),
        RelayControlCard(
          title: 'Fan',
          subtitle: '',
          icon: Icons.air,
          isOn: _fanOn,
          isOverride: _manualOverride,
          timerMinutes: _fanTimerMinutes,
          remainingSec: _fanRemainingSec,
          enabled: !_busy,
          onTogglePower: (v) => _setPower('fan', v),
          onToggleOverride: _setGlobalOverride,
          onSelectTimer: (v) => _setTimer('fan', v),
        ),
        RelayControlCard(
          title: 'Light Bulb',
          subtitle: '',
          icon: Icons.lightbulb_outline,
          isOn: _lightOn,
          isOverride: _manualOverride,
          timerMinutes: _lightTimerMinutes,
          remainingSec: _lightRemainingSec,
          enabled: !_busy,
          onTogglePower: (v) => _setPower('light', v),
          onToggleOverride: _setGlobalOverride,
          onSelectTimer: (v) => _setTimer('light', v),
        ),
      ],
    );
  }
}