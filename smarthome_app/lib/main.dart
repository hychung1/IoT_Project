import 'package:flutter/material.dart';
import 'home_screen/home_screen.dart';
import 'login_screen/login_screen.dart';
import 'services/session_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = await SessionStore.load();
  runApp(SmartHomeApp(session: session));
}

class SmartHomeApp extends StatelessWidget {
  final DeviceSession? session;

  const SmartHomeApp({super.key, this.session});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Home Control',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
      home: session == null
          ? const LoginScreen()
          : HomeScreen(deviceIp: session!.ip, deviceCode: session!.code),
    );
  }
}
