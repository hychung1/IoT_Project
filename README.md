# IoT Smart Home Project

This repository contains the code for an IoT Smart Home project.

## Structure

- `doAn_IoT/`: PlatformIO/ESP32 firmware project. The `doAn_IoT/.pio/build/` directory is ignored.
- `SmartHome/`: Supporting files for the SmartHome prototype. Only `SmartHome/SmartHome_v1.ino` is tracked here.
- `smarthome_app/`: Flutter mobile app for pairing, dashboard control, summaries, and settings.

## smarthome_app

The Flutter app includes:
- Device pairing by entering the ESP32 device code and sending Wi-Fi credentials to the ESP32 provisioning endpoint.
- Dashboard controls for fan and light override/timers.
- Temperature summary chart with daily/monthly/yearly views.
- Settings screen for Wi-Fi, MQTT, NTP, and automation/alert options.

## Notes

- The Flutter app currently contains UI placeholders for MQTT control, telemetry history, and remote settings persistence until the device/backend protocol is finalized.
