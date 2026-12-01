class TelemetryLog {
  final DateTime time;
  final double temperature;
  final double humidity;

  const TelemetryLog({required this.time, required this.temperature, required this.humidity});

  factory TelemetryLog.fromJson(Map<String, dynamic> json) {
    final raw = (json['recorded_at'] ?? json['time'] ?? '').toString();
    // SQLite exports use "YYYY-MM-DD HH:mm:ss"; DateTime.parse expects ISO 8601.
    final parsed = DateTime.tryParse(raw.replaceFirst(' ', 'T')) ?? DateTime.now();
    return TelemetryLog(
      time: parsed,
      temperature: (json['temperature'] ?? json['temp'] ?? 0).toDouble(),
      humidity: (json['humidity'] ?? json['hum'] ?? 0).toDouble(),
    );
  }
}
