# IoT Smart Home Project

One ESP32, one Flutter phone app, and a Linux/Node-RED server on the home lab network.

## Structure

- `doAn_IoT/`: PlatformIO ESP32 firmware (`src/main.cpp`).
- `SmartHome/SmartHome_v1/SmartHome_v1.ino`: Arduino IDE copy of the same firmware. Keep it in sync with `doAn_IoT/src/main.cpp`.
- `smarthome.db`: SQLite snapshot exported from the Linux server (tables `telemetry` and `events`).
- `smarthome_app/`: Flutter app for pairing, dashboard control, summaries, and settings.

## Network contract

Defaults are in `smarthome_app/lib/models/device_config.dart` and `doAn_IoT/src/main.cpp`.

- Phone ↔ ESP32 setup AP: `SmartHome_Setup` / `12345678`, `http://192.168.4.1`.
  - `POST /pair` with `code`
  - `POST /provision` with `code`, `ssid`, `password` → JSON `{ok, beep, ip}`. AP shuts down after the response; switch the phone to home Wi-Fi.
  - Hold the indoor button for 3 s to restart the setup AP.
- ESP32 ↔ MQTT broker on `192.168.10.10:1883`:
  - publishes `smarthome/telemetry` every 5 s
  - publishes `smarthome/events`
  - subscribes `smarthome/cmd/relay` with `{"device":"fan|light","state":bool,"override":bool,"timerSec":int}`
- Phone ↔ Node-RED on `http://192.168.10.10:1880`:
  - `GET /telemetry?range=daily|monthly|yearly` → JSON list of rows with `recorded_at`, `temperature`, `humidity` (matches `smarthome.db`)
  - `POST /relay` → same JSON as the MQTT command; Node-RED republishes it to `smarthome/cmd/relay`
- ESP32 HTTP `/config` (on its LAN IP) saves MQTT host/port and NTP server from the Settings tab.

## Notes

- The app's Daily/Monthly/Yearly chart reads real rows from Node-RED/SQLite; it has no bundled sample data.
- Fan/light switches send commands through Node-RED. Sensor automation, manual override, and auto-off timers run on the ESP32.
- AI/voice is a placeholder sheet only.
