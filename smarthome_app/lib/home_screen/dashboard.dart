import 'dart:async';
import 'package:flutter/material.dart';
import '../widgets/relay_control_card.dart';

class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key});

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  bool _fanOverride = false;
  bool _fanOn = false;
  int _fanTimerMinutes = 0;
  int _fanRemainingSec = 0;

  bool _lightOverride = false;
  bool _lightOn = false;
  int _lightTimerMinutes = 0;
  int _lightRemainingSec = 0;

  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _fanRemainingSec = _tick(_fanRemainingSec, () => _fanOn = false);
        _lightRemainingSec = _tick(_lightRemainingSec, () => _lightOn = false);
      });
    });
  }

  int _tick(int sec, VoidCallback onDone) {
    if (sec <= 0) return 0;
    if (sec == 1) {
      onDone();
      // shortcut: timer only updates UI; wire to MQTT relay OFF command when broker is connected.
      return 0;
    }
    return sec - 1;
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _setPower(String device, bool on) {
    setState(() {
      if (device == 'fan') {
        _fanOn = on;
        _fanOverride = true; // manual action overrides sensor auto-control until user returns to auto
      } else {
        _lightOn = on;
        _lightOverride = true;
      }
    });
    // shortcut: publish MQTT command for GPIO 26/25 when MQTT service is wired.
  }

  void _setOverride(String device, bool value) {
    setState(() {
      if (device == 'fan') {
        _fanOverride = value;
      } else {
        _lightOverride = value;
      }
    });
  }

  void _setTimer(String device, int? mins) {
    final m = mins ?? 0;
    setState(() {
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
          onTogglePower: (v) => _setPower('light', v),
          onToggleOverride: (v) => _setOverride('light', v),
          onSelectTimer: (v) => _setTimer('light', v),
        ),
      ],
    );
  }
}
