# smarthome_app

Flutter control app for the ESP32 Smart Home project. It pairs the board to Wi-Fi, controls the fan
and light relays through Node-RED, shows live sensor readings and temperature history, and saves MQTT
settings on the ESP32.

## Screens

- **Pair / Login**: enter the device code shown on the ESP32 LCD, join the `SmartHome_Setup` AP, send
  home Wi-Fi credentials, then beep-confirm.
- **Dashboard**: live temperature, humidity, LDR and PIR tiles; fan/light power, sensor override, and
  per-device auto-off timers.
- **Summary**: temperature chart with Daily / Monthly / Yearly ranges, read from Node-RED.
- **Settings**: MQTT broker/port and re-pair.

## Requirements

- Flutter SDK (stable) with an Android toolchain.
- A phone on the same network as the Node-RED server (`192.168.10.10:1880` by default).

## Run and build

```sh
flutter pub get
flutter devices          # find your phone id
flutter run -d <device-id>
flutter test
```

Release APK:

```sh
flutter build apk --release
# smarthome_app/build/app/outputs/flutter-apk/app-release.apk
```

## Configuration

Edit `lib/models/device_config.dart`:

- `espBaseUrl`: setup AP address (`http://192.168.4.1`).
- `nodeRedBaseUrl`: Node-RED host/port (`http://192.168.10.10:1880`).
- `telemetryPath` / `relayPath` / `latestPath`: `/telemetry`, `/relay`, `/latest`.

MQTT is disabled on the ESP32 until you save a broker in Settings. The app does not connect to MQTT
directly; it posts relay commands to Node-RED.

## Pairing flow

1. ESP32 starts `SmartHome_Setup` (`12345678`) when it has no Wi-Fi.
2. Phone joins that AP, app calls `POST /pair` to verify the device code.
3. App calls `POST /provision` with the home Wi-Fi credentials; the ESP32 beeps and returns its LAN IP.
4. App saves the IP and code and calls `POST /done`, then you switch the phone to home Wi-Fi.
5. Next launch opens the dashboard directly. Settings → Change Wi-Fi / re-pair clears the saved session.

The saved IP/code live in `shared_preferences` (`lib/services/session_store.dart`).

## Project layout

```
lib/
  main.dart                 app entry; restores the saved session
  models/                   device config and telemetry models
  login_screen/             pairing UI and /pair client
  home_screen/              dashboard, summary, settings
  services/                 provisioning, Node-RED client, session store
  widgets/                  relay card and AI placeholder sheet
test/                       API and widget tests
```

## Notes

- The dashboard sensor tiles poll `GET /latest` every 5 s; the chart reads `/telemetry`. Without
  Node-RED/telemetry they show empty values. Server setup steps are in the root `README.md`.
- There is no NTP setting: the lab router has no internet, so the ESP32 keeps no clock and the LCD
  shows sensors only.
- AI/voice is a placeholder sheet only.
- The app uses the platform HTTP client, so plain `http://` to the LAN is expected for this project.
