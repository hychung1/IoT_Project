import 'package:flutter/material.dart';

import '../models/telemetry_log.dart';
import '../services/sqlite_api_service.dart';

class SummaryTab extends StatefulWidget {
  const SummaryTab({super.key});

  @override
  State<SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<SummaryTab> {
  final _api = NodeRedApiService();
  String _range = 'Daily';
  late Future<List<TelemetryLog>> _telemetry;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _telemetry = _api.fetchTelemetry(_range);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Temperature Logs', style: Theme.of(context).textTheme.titleLarge)),
              DropdownButton<String>(
                value: _range,
                items: const [
                  DropdownMenuItem(value: 'Daily', child: Text('Daily')),
                  DropdownMenuItem(value: 'Monthly', child: Text('Monthly')),
                  DropdownMenuItem(value: 'Yearly', child: Text('Yearly')),
                ],
                onChanged: (v) {
                  if (v == null || v == _range) return;
                  setState(() {
                    _range = v;
                    _reload();
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FutureBuilder<List<TelemetryLog>>(
                  future: _telemetry,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(child: Text('Could not load telemetry: ${snapshot.error}'));
                    }
                    final logs = snapshot.data ?? const <TelemetryLog>[];
                    if (logs.isEmpty) {
                      return const Center(child: Text('No telemetry rows in this range yet.'));
                    }
                    final values = logs.map((e) => e.temperature).toList();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$_range view (°C)  •  ${logs.length} rows  •  latest ${logs.last.temperature.toStringAsFixed(1)}°C'),
                        const SizedBox(height: 12),
                        Expanded(child: CustomPaint(painter: _TempLinePainter(values), child: const SizedBox.expand())),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TempLinePainter extends CustomPainter {
  final List<double> values;
  _TempLinePainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final minVal = values.reduce((a, b) => a < b ? a : b) - 1;
    final maxVal = values.reduce((a, b) => a > b ? a : b) + 1;
    final span = maxVal == minVal ? 1.0 : maxVal - minVal;

    final grid = Paint()..color = Colors.grey.withValues(alpha: 0.25)..strokeWidth = 1;
    for (int i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final line = Paint()..color = Colors.teal..strokeWidth = 3..style = PaintingStyle.stroke;
    final path = Path();
    for (int i = 0; i < values.length; i++) {
      final x = values.length == 1 ? size.width / 2 : size.width * i / (values.length - 1);
      final y = size.height - ((values[i] - minVal) / span * size.height);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      canvas.drawCircle(Offset(x, y), 4, Paint()..color = Colors.teal);
    }
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _TempLinePainter oldDelegate) => oldDelegate.values != values;
}
