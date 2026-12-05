CREATE TABLE IF NOT EXISTS telemetry (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  recorded_at TEXT DEFAULT (datetime('now', 'localtime')),
  temperature REAL,
  humidity REAL,
  ldr INTEGER,
  pir INTEGER,
  reed_open INTEGER,
  relay_fan INTEGER,
  relay_light INTEGER
);

CREATE TABLE IF NOT EXISTS events (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  recorded_at TEXT DEFAULT (datetime('now', 'localtime')),
  source TEXT,
  event_type TEXT,
  detail TEXT
);
