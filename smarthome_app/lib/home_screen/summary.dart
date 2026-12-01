import 'package:flutter/material.dart';

class SummaryTab extends StatefulWidget {
  const SummaryTab({super.key});

  @override
  State<SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<SummaryTab> {
  String _range = 'Daily';

  // shortcut: hardcoded sample data until SQL/MQTT telemetry endpoint is wired.
  List<double> get _series => switch (_range) {
        'Monthly' => [28.4, 29.1, 30.2, 29.8, 28.9, 27.6, 28.5],
        'Yearly' => [26.5, 27.8, 29.5, 31.2, 32.0, 30.8, 29.4, 29.1, 28.7, 28.2, 27.5, 26.8],
        _ => [27.0, 27.5, 28.8, 30.1, 31.0, 29.6, 28.3],
      };

  @override
  Widget build(BuildContext context) {
    final values = _series;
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
                onChanged: (v) => setState(() => _range = v ?? 'Daily'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$_range view (°C)'),
                    const SizedBox(height: 12),
                    Expanded(child: CustomPaint(painter: _TempLinePainter(values), child: const SizedBox.expand())),
                  ],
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
