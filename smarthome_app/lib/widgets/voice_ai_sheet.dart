import 'package:flutter/material.dart';

class VoiceAiSheet extends StatelessWidget {
  const VoiceAiSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.record_voice_over, size: 44),
          SizedBox(height: 12),
          Text('Voice / AI Assistant', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          SizedBox(height: 8),
          Text('Planned for the end of the project. No function yet.', textAlign: TextAlign.center),
          SizedBox(height: 12),
        ],
      ),
    );
  }
}
