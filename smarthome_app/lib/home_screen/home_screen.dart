import 'package:flutter/material.dart';

import '../widgets/voice_ai_sheet.dart';
import 'dashboard.dart';
import 'settings.dart';
import 'summary.dart';

class HomeScreen extends StatefulWidget {
  final String deviceIp;
  final String deviceCode;

  const HomeScreen({super.key, required this.deviceIp, required this.deviceCode});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    const titles = ['Dashboard', 'Summary', 'Settings'];
    final pages = <Widget>[
      const DashboardTab(),
      const SummaryTab(),
      SettingsTab(deviceIp: widget.deviceIp, deviceCode: widget.deviceCode),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_tabIndex]),
        actions: [
          IconButton(
            tooltip: 'AI / Voice Assistant',
            onPressed: () => showModalBottomSheet(context: context, builder: (_) => const VoiceAiSheet()),
            icon: const Icon(Icons.record_voice_over),
          ),
        ],
      ),
      body: IndexedStack(index: _tabIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.show_chart_outlined), selectedIcon: Icon(Icons.show_chart), label: 'Summary'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}
