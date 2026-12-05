# IoT Smart Home Project

One ESP32, one Flutter phone app, and a Linux/Node-RED server on the home lab network. The ESP32
reads sensors, drives two relays and a servo door lock, and exposes a small HTTP server for pairing.
The app pairs the board to Wi-Fi, then controls relays and reads history through Node-RED.

## Structure

- `doAn_IoT/`: PlatformIO ESP32 firmware (`src/main.cpp`).
- `SmartHome/SmartHome_v2/SmartHome_v2.ino`: Arduino IDE copy of the same firmware. Keep it in sync with `doAn_IoT/src/main.cpp`.
- `smarthome.db`: SQLite snapshot exported from the Linux server (tables `telemetry` and `events`).
- `smarthome_app/`: Flutter app for pairing, dashboard control, summaries, and settings.

## Hardware

| Part | ESP32 pin |
| --- | --- |
| DHT11 data | GPIO 4 |
| PIR motion | GPIO 13 |
| LDR (analog) | GPIO 34 |
| Reed switch (door) | GPIO 27 |
| Indoor button | GPIO 16 |
| Servo (door lock) | GPIO 17 |
| Buzzer | GPIO 14 |
| Fan relay | GPIO 26 |
| Light relay | GPIO 25 |
| RFID SS / RST | GPIO 5 / GPIO 2 |
| LCD1602 I2C (0x27) | SDA/SCL |

Relays are active-low. The servo is locked at 100° and opens at 0°.

## Firmware

PlatformIO (from `doAn_IoT/`):

```sh
pio run -t upload
pio device monitor
```

Or open `SmartHome/SmartHome_v2/SmartHome_v2.ino` in the Arduino IDE and select the ESP32 board.
Library versions are listed in `doAn_IoT/platformio.ini`.

On first boot the ESP32 creates a random device code, stores it in NVS, and shows it on the LCD while
the setup AP is running. The code is also printed to serial as `[BOOT] Device code:`.

## App

```sh
cd smarthome_app
flutter pub get
flutter run -d <device-id>
flutter test
```

Build a release APK with `flutter build apk --release` (output in
`smarthome_app/build/app/outputs/flutter-apk/`). `flutter devices` lists connected phones.

## Pairing

1. Power the ESP32. If it is not connected to Wi-Fi it starts the `SmartHome_Setup` AP
   (`12345678`). Hold the indoor button for 3 s to restart the AP later.
2. Join `SmartHome_Setup` from the phone and open the app.
3. Enter the device code shown on the LCD, then the home Wi-Fi SSID/password.
4. Tap **Connect & Beep Confirm**. The ESP32 beeps and joins the home Wi-Fi.
5. Switch the phone to home Wi-Fi. The app saves the ESP32 IP and code, so later launches go
   straight to the dashboard. Use Settings → Change Wi-Fi / re-pair to clear it.

## Network contract

Defaults are in `smarthome_app/lib/models/device_config.dart` and `doAn_IoT/src/main.cpp`.

- Phone ↔ ESP32 setup AP: `SmartHome_Setup` / `12345678`, `http://192.168.4.1`.
  - `POST /pair` with `code`
  - `POST /provision` with `code`, `ssid`, `password` → JSON `{ok, beep, ip}`. The AP stays up so a lost reply can be recovered from `/status`.
  - `POST /done` lets the ESP shut the AP down after the app has the IP; then switch the phone to home Wi-Fi.
  - Hold the indoor button for 3 s to restart the setup AP (a short press unlocks the door).
- ESP32 ↔ MQTT broker (default off until you save a broker in Settings, e.g. `192.168.10.10:1883`):
  - publishes `smarthome/telemetry` every 5 s
  - publishes `smarthome/events`
  - subscribes `smarthome/cmd/relay` with `{"device":"fan|light","state":bool,"override":bool,"timerSec":int}`
- Phone ↔ Node-RED on `http://192.168.10.10:1880`:
  - `GET /telemetry?range=daily|monthly|yearly` → JSON list of rows with `recorded_at`, `temperature`, `humidity` (matches `smarthome.db`)
  - `GET /latest` → latest raw row with `temp`, `hum`, `ldr`, `motion` for the dashboard tiles
  - `POST /relay` → same JSON as the MQTT command; Node-RED republishes it to `smarthome/cmd/relay`
- ESP32 HTTP `/config` (on its LAN IP, requires the device code) saves MQTT host/port from the Settings tab.

The Node-RED flow and SQLite schema are in `node-red/`: import `smarthome-flow.json` and point its
SQLite config at your database file (the app expects Node-RED on the same host as the MQTT broker).

## Node-RED server (Linux VM)

The lab router has no internet, so the VM must be on the same LAN (bridged adapter, not NAT) and
reachable as `192.168.10.10` — that address is compiled into the app.

```sh
sudo apt install -y mosquitto mosquitto-clients sqlite3 build-essential
bash <(curl -sL https://raw.githubusercontent.com/node-red/linux-installers/master/deb/update-nodejs-and-nodered)
sudo systemctl enable --now nodered
cd ~/.node-red && npm install node-red-node-sqlite
sudo systemctl restart nodered
```

The ESP32 connects to MQTT without credentials, so Mosquitto must allow anonymous clients on the LAN:

```sh
sudo tee /etc/mosquitto/conf.d/smarthome.conf >/dev/null <<'EOF'
listener 1883 0.0.0.0
allow_anonymous true
EOF
sudo systemctl restart mosquitto
```

Create the database, import `node-red/smarthome-flow.json` from the Node-RED editor, set the
SQLite config path in the flow (e.g. `/home/YOURUSER/smarthome/smarthome.db`), and Deploy. Then save
`192.168.10.10` / `1883` in the app's Settings.

```sh
mkdir -p ~/smarthome
sqlite3 ~/smarthome/smarthome.db < node-red/schema.sql
curl -s 'http://localhost:1880/telemetry?range=daily'
sqlite3 ~/smarthome/smarthome.db "select count(*), max(recorded_at) from telemetry;"
```

## Notes

- The app's Daily/Monthly/Yearly chart reads real rows from Node-RED/SQLite; the dashboard tiles read `/latest`.
- Fan/light switches send commands through Node-RED. Sensor automation, manual override, and auto-off timers run on the ESP32.
- The lab router has no internet: the firmware does not use NTP, so there is no clock and no time/date on the LCD. The light automation uses the LDR only.
- AI/voice is a placeholder sheet only.
- `doAn_IoT/src/main.cpp` and `SmartHome/SmartHome_v2/SmartHome_v2.ino` must stay in sync (only the `validUID` value differs on the flashed board).
