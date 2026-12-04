import 'package:flutter/material.dart';
import '../home_screen/home_screen.dart';
import '../services/provisioning_service.dart';
import '../services/session_store.dart';
import 'auth.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _codeController = TextEditingController();
  final _ssidController = TextEditingController();
  final _passwordController = TextEditingController();
  final _auth = DeviceAuthService();
  final _provision = EspProvisioningService();

  bool _codeVerified = false;
  bool _isBusy = false;
  bool _obscurePass = true;
  String? _statusMessage;

  Future<void> _handleVerifyCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      setState(() => _statusMessage = 'Please enter your device code.');
      return;
    }
    setState(() {
      _isBusy = true;
      _statusMessage = 'Checking code on ESP32... Connect to SmartHome_Setup Wi-Fi first.';
    });
    final ok = await _auth.verifyDeviceCode(code);
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _codeVerified = ok;
      _statusMessage = ok ? 'Device verified. Enter your home Wi-Fi.' : 'Invalid device code or ESP32 not reachable.';
    });
  }

  Future<void> _handleWifiSetup() async {
    final ssid = _ssidController.text.trim();
    if (ssid.isEmpty) {
      setState(() => _statusMessage = 'Please enter a Wi-Fi network name.');
      return;
    }
    setState(() {
      _isBusy = true;
      _statusMessage = 'Sending Wi-Fi credentials to ESP32...';
    });

    final code = _codeController.text.trim();
    final ip = await _provision.connectEspToWifi(
      deviceCode: code,
      ssid: ssid,
      password: _passwordController.text,
    );
    if (ip != null) await SessionStore.save(DeviceSession(ip: ip, code: code));
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (ip != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('ESP32 beeped and joined Wi-Fi at $ip. Switch your phone to home Wi-Fi.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => HomeScreen(deviceIp: ip, deviceCode: code)),
      );
    } else {
      setState(() => _statusMessage = 'Wi-Fi setup failed. Check SSID/password and ESP32 connection.');
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _ssidController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pair ESP32 Device')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.home_outlined, size: 52),
              const SizedBox(height: 12),
              Text('Connect Your Smart Home', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _codeController,
                        enabled: !_codeVerified && !_isBusy,
                        decoration: const InputDecoration(
                          labelText: 'Enter your device code',
                          hintText: 'Shown on the ESP32 LCD',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.key),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (!_codeVerified)
                        FilledButton(
                          onPressed: _isBusy ? null : _handleVerifyCode,
                          child: _isBusy
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Verify Code'),
                        )
                      else
                        Row(
                          children: [
                            const Icon(Icons.check_circle, color: Colors.green),
                            const SizedBox(width: 8),
                            const Expanded(child: Text('Code accepted')),
                            TextButton(
                              onPressed: _isBusy ? null : () => setState(() => _codeVerified = false),
                              child: const Text('Change'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              if (_codeVerified) ...[
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Wi-Fi Configuration', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _ssidController,
                          enabled: !_isBusy,
                          decoration: const InputDecoration(labelText: 'Wi-Fi Name (SSID)', border: OutlineInputBorder(), prefixIcon: Icon(Icons.wifi)),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _passwordController,
                          enabled: !_isBusy,
                          obscureText: _obscurePass,
                          decoration: InputDecoration(
                            labelText: 'Wi-Fi Password',
                            border: const OutlineInputBorder(),
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              icon: Icon(_obscurePass ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setState(() => _obscurePass = !_obscurePass),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _isBusy ? null : _handleWifiSetup,
                          icon: _isBusy
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.volume_up),
                          label: const Text('Connect & Beep Confirm'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: 14),
                Text(_statusMessage!, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
