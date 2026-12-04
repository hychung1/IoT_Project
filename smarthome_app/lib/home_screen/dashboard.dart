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

  bool _fanOverride = false;
  bool _fanOn = false;
  int _fanTimerMinutes = 0;
  int _fanRemainingSec = 0;

  bool _lightOverride = false;
  bool _lightOn = false;
  int _lightTimerMinutes = 0;
  int _lightRemainingSec = 0;

  bool _busy = false;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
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
    super.dispose();
  }

  Future<bool?> _send(String device, {required bool state, required bool override, int timerSec = 0}) async {
    final result = await _api.sendRelayCommand(device: device, state: state, override: override, timerSec: timerSec);
    if (!mounted) return result;
    if (result == false) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Node-RED rejected the command.')));
    } else if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Node-RED did not answer. Relay state is unknown.')));
    }
    return result;
  }

  Future<void> _setPower(String device, bool on) async {
    if (_busy) return;
    final previousOn = device == 'fan' ? _fanOn : _lightOn;
    final previousOverride = device == 'fan' ? _fanOverride : _lightOverride;
    setState(() {
      _busy = true;
      if (device == 'fan') {
        _fanOn = on;
        _fanOverride = true;
      } else {
        _lightOn = on;
        _lightOverride = true;
      }
    });

    final ok = await _send(device, state: on, override: true);
    if (ok == false && mounted) {
      setState(() {
        if (device == 'fan') {
          _fanOn = previousOn;
          _fanOverride = previousOverride;
        } else {
          _lightOn = previousOn;
          _lightOverride = previousOverride;
        }
      });
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setOverride(String device, bool value) async {
    if (_busy) return;
    final previousOverride = device == 'fan' ? _fanOverride : _lightOverride;
    final state = device == 'fan' ? _fanOn : _lightOn;
    final timerSec = (device == 'fan' ? _fanRemainingSec : _lightRemainingSec);
    setState(() {
      _busy = true;
      if (device == 'fan') {
        _fanOverride = value;
      } else {
        _lightOverride = value;
      }
    });

    final ok = await _send(device, state: state, override: value, timerSec: timerSec);
    if (ok == false && mounted) {
      setState(() {
        if (device == 'fan') {
          _fanOverride = previousOverride;
        } else {
          _lightOverride = previousOverride;
        }
      });
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setTimer(String device, int? mins) async {
    if (_busy) return;
    final m = mins ?? 0;
    final previousOn = device == 'fan' ? _fanOn : _lightOn;
    final previousOverride = device == 'fan' ? _fanOverride : _lightOverride;
    final previousMinutes = device == 'fan' ? _fanTimerMinutes : _lightTimerMinutes;
    final previousRemaining = device == 'fan' ? _fanRemainingSec : _lightRemainingSec;

    setState(() {
      _busy = true;
      if (device == 'fan') {
        _fanTimerMinutes = m;
        _fanRemainingSec = m * 60;
        if (m > 0) {
          _fanOverride = true;
          _fanOn = true;
        }
      } else {
        _lightTimerMinutes = m;
        _lightRemainingSec = m * 60;
        if (m > 0) {
          _lightOverride = true;
          _lightOn = true;
        }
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
        if (device == 'fan') {
          _fanTimerMinutes = previousMinutes;
          _fanRemainingSec = previousRemaining;
          _fanOn = previousOn;
          _fanOverride = previousOverride;
        } else {
          _lightTimerMinutes = previousMinutes;
          _lightRemainingSec = previousRemaining;
          _lightOn = previousOn;
          _lightOverride = previousOverride;
        }
      });
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        RelayControlCard(
          title: 'Fan (GPIO 26)',
          subtitle: _fanOverride ? 'Manual override - sensors ignored' : 'Auto mode - temp sensor controls fan',
          icon: Icons.air,
          isOn: _fanOn,
          isOverride: _fanOverride,
          timerMinutes: _fanTimerMinutes,
          remainingSec: _fanRemainingSec,
          enabled: !_busy,
          onTogglePower: (v) => _setPower('fan', v),
          onToggleOverride: (v) => _setOverride('fan', v),
          onSelectTimer: (v) => _setTimer('fan', v),
        ),
        RelayControlCard(
          title: 'Light Bulb (GPIO 25)',
          subtitle: _lightOverride ? 'Manual override - sensors ignored' : 'Auto mode - LDR/night schedule controls light',
          icon: Icons.lightbulb_outline,
          isOn: _lightOn,
          isOverride: _lightOverride,
          timerMinutes: _lightTimerMinutes,
          remainingSec: _lightRemainingSec,
          enabled: !_busy,
          onTogglePower: (v) => _setPower('light', v),
          onToggleOverride: (v) => _setOverride('light', v),
          onSelectTimer: (v) => _setTimer('light', v),
        ),
      ],
    );
  }
}
