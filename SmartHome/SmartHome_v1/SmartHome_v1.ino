#include <Arduino.h>
#include <Wire.h>
#include <LiquidCrystal_I2C.h>
#include <DHT.h>
#include <ESP32Servo.h>
#include <SPI.h>
#include <MFRC522.h>
#include <WiFi.h>
#include <WebServer.h>
#include <Preferences.h>
#include <PubSubClient.h>
#include <ArduinoJson.h>
#include <esp_system.h>
#include <time.h>

// ==========================================
// 1. SECRET DEVICE CODE & PROVISIONING AP
// ==========================================
String deviceCode = ""; // per-device, generated once and shown on the LCD
const char* AP_SSID            = "SmartHome_Setup";
const char* AP_PASS            = "12345678";

const long  gmtOffset_sec      = 7 * 3600;     // UTC+7
const int   daylightOffset_sec = 0;

String savedSsid   = "";
String savedPass   = "";
String mqttHost    = "";
int    mqttPort    = 1883;
String ntpServer   = "pool.ntp.org";

const char* TOPIC_TELEMETRY = "smarthome/telemetry";
const char* TOPIC_EVENTS    = "smarthome/events";
const char* TOPIC_CMD_RELAY = "smarthome/cmd/relay";

bool isWifiConnected = false;
bool apModeActive    = false;
bool apStopRequested = false;
unsigned long apStopAt = 0;
unsigned long lastWiFiCheckTime = 0;
unsigned long lastMqttReconnectMs = 0;
unsigned long lastTelemetryPublishMs = 0;
const unsigned long WIFI_CHECK_INTERVAL = 30000;
const unsigned long MQTT_RECONNECT_INTERVAL = 5000;
const unsigned long TELEMETRY_INTERVAL_MS = 5000;

Preferences prefs;
WebServer server(80);
WiFiClient wifiClient;
PubSubClient mqttClient(wifiClient);

// ==========================================
// 2. PIN CONFIG
// ==========================================
#define DHTPIN        4
#define DHTTYPE       DHT11

#define PIR_PIN       13
#define LDR_PIN       34
#define REED_PIN      27
#define EXIT_BTN_PIN  16

#define SERVO_PIN     17
#define BUZZER_PIN    14

#define RELAY_FAN     26
#define RELAY_LIGHT   25

#define SS_PIN        5
#define RST_PIN       2

#define RELAY_ON      LOW
#define RELAY_OFF     HIGH

// ==========================================
// 3. VALID RFID UID
// ==========================================
const String validUID = "01 02 03 04";

// ==========================================
// 4. GLOBALS & DOOR STATE
// ==========================================
LiquidCrystal_I2C lcd(0x27, 16, 2);
DHT dht(DHTPIN, DHTTYPE);
Servo doorServo;
MFRC522 rfid(SS_PIN, RST_PIN);

unsigned long lastMotionTime = 0;
const unsigned long OFF_TIMEOUT = 10000;

bool fanOverride = false;
bool fanManualOn = false;
unsigned long fanTimerEndMs = 0;

bool lightOverride = false;
bool lightManualOn = false;
unsigned long lightTimerEndMs = 0;

bool currentFanRelayOn = false;
bool currentLightRelayOn = false;

unsigned long exitPressedAt = 0;
bool exitWasPressed = false;

enum DoorLockState { LOCKED, UNLOCKED_WAIT_OPEN, UNLOCKED_WAIT_CLOSE };
DoorLockState lockState = LOCKED;

unsigned long doorClosedTimer = 0;
const unsigned long LOCK_DELAY = 2000;
unsigned long doorOpenTimeoutTimer = 0;
const unsigned long OPEN_TIMEOUT = 5000;

unsigned long lastDisplayToggle = 0;
bool showClockScreen = false;

// ==========================================
// 5. BUZZER HELPERS
// ==========================================
void playBuzzerBeep(int freq, int durationMs) {
  tone(BUZZER_PIN, freq, durationMs);
  delay(durationMs);
  noTone(BUZZER_PIN);
}

void playProvisionSuccessBeep() {
  playBuzzerBeep(2200, 120);
  delay(80);
  playBuzzerBeep(2600, 160);
}

void playWrongCardAlert() {
  for (int i = 0; i < 3; i++) {
    playBuzzerBeep(500, 100);
    delay(50);
  }
}

// ==========================================
// 6. MQTT & RELAY COMMANDS
// ==========================================
void publishEvent(const char* eventType, const String& detail) {
  if (!mqttClient.connected()) return;
  JsonDocument doc;
  doc["event"] = eventType;
  doc["detail"] = detail;
  doc["uptimeMs"] = millis();

  String out;
  serializeJson(doc, out);
  mqttClient.publish(TOPIC_EVENTS, out.c_str());
}

void setFanRelay(bool on) {
  currentFanRelayOn = on;
  digitalWrite(RELAY_FAN, on ? RELAY_ON : RELAY_OFF);
}

void setLightRelay(bool on) {
  currentLightRelayOn = on;
  digitalWrite(RELAY_LIGHT, on ? RELAY_ON : RELAY_OFF);
}

void handleRelayCommandPayload(const String& payload) {
  JsonDocument doc;
  DeserializationError err = deserializeJson(doc, payload);
  if (err) {
    Serial.print("[MQTT][JSON] Parse error: ");
    Serial.println(err.c_str());
    return;
  }

  const char* device = doc["device"] | "";
  bool hasOverrideField = doc["override"].is<bool>();
  bool overrideVal = doc["override"] | true;
  bool state = doc["state"] | false;
  int timerSec = doc["timerSec"] | 0;
  unsigned long now = millis();

  if (strcmp(device, "fan") == 0) {
    if (hasOverrideField && !overrideVal) {
      fanOverride = false;
      fanTimerEndMs = 0;
      publishEvent("fan_mode", "auto");
      return;
    }
    fanOverride = true;
    fanManualOn = timerSec > 0 ? true : state;
    fanTimerEndMs = timerSec > 0 ? now + (unsigned long)timerSec * 1000UL : 0;
    setFanRelay(fanManualOn);
    publishEvent("fan_override", fanManualOn ? "on" : "off");
  } else if (strcmp(device, "light") == 0) {
    if (hasOverrideField && !overrideVal) {
      lightOverride = false;
      lightTimerEndMs = 0;
      publishEvent("light_mode", "auto");
      return;
    }
    lightOverride = true;
    lightManualOn = timerSec > 0 ? true : state;
    lightTimerEndMs = timerSec > 0 ? now + (unsigned long)timerSec * 1000UL : 0;
    setLightRelay(lightManualOn);
    publishEvent("light_override", lightManualOn ? "on" : "off");
  }
}

void mqttCallback(char* topic, byte* payload, unsigned int length) {
  String msg;
  msg.reserve(length);
  for (unsigned int i = 0; i < length; i++) msg += (char)payload[i];
  if (strcmp(topic, TOPIC_CMD_RELAY) == 0) handleRelayCommandPayload(msg);
}

void ensureMqttConnected() {
  if (!isWifiConnected || mqttHost.length() == 0 || mqttClient.connected()) return;
  if (millis() - lastMqttReconnectMs < MQTT_RECONNECT_INTERVAL) return;
  lastMqttReconnectMs = millis();

  mqttClient.setServer(mqttHost.c_str(), mqttPort);
  mqttClient.setCallback(mqttCallback);

  String clientId = "esp32-smarthome-" + String((uint32_t)ESP.getEfuseMac(), HEX);
  if (mqttClient.connect(clientId.c_str())) {
    mqttClient.subscribe(TOPIC_CMD_RELAY);
    publishEvent("mqtt_connected", WiFi.localIP().toString());
  } else {
    Serial.print("[MQTT] connect failed, rc=");
    Serial.println(mqttClient.state());
  }
}

void publishTelemetry(float temp, float hum, int ldrVal, bool hasPerson, int reedState) {
  if (!mqttClient.connected()) return;
  if (millis() - lastTelemetryPublishMs < TELEMETRY_INTERVAL_MS) return;
  lastTelemetryPublishMs = millis();

  JsonDocument doc;
  doc["temp"] = temp;
  doc["hum"] = hum;
  doc["ldr"] = ldrVal;
  doc["motion"] = hasPerson ? 1 : 0;
  doc["doorOpen"] = (reedState == HIGH) ? 1 : 0;
  doc["fanOn"] = currentFanRelayOn;
  doc["lightOn"] = currentLightRelayOn;
  doc["fanOverride"] = fanOverride;
  doc["lightOverride"] = lightOverride;

  String out;
  serializeJson(doc, out);
  mqttClient.publish(TOPIC_TELEMETRY, out.c_str());
}

// ==========================================
// 7. NVS STORAGE & PROVISIONING HTTP SERVER
// ==========================================
void loadConfigFromNVS() {
  prefs.begin("smarthome", true);
  savedSsid = prefs.getString("ssid", "");
  savedPass = prefs.getString("pass", "");
  mqttHost  = prefs.getString("mqtt_host", "");
  mqttPort  = prefs.getInt("mqtt_port", 1883);
  ntpServer = prefs.getString("ntp_srv", "pool.ntp.org");
  prefs.end();
}

void loadOrCreateDeviceCode() {
  prefs.begin("smarthome", false);
  deviceCode = prefs.getString("dev_code", "");
  if (deviceCode.length() == 0) {
    char buf[12];
    snprintf(buf, sizeof(buf), "SH-%06u", (unsigned)(esp_random() % 1000000));
    deviceCode = buf;
    prefs.putString("dev_code", deviceCode);
  }
  prefs.end();
  Serial.print("[BOOT] Device code: ");
  Serial.println(deviceCode);
}

void saveWifiToNVS(const String& ssid, const String& pass) {
  prefs.begin("smarthome", false);
  prefs.putString("ssid", ssid);
  prefs.putString("pass", pass);
  prefs.end();
  savedSsid = ssid;
  savedPass = pass;
}

void startProvisioningAP() {
  if (apModeActive) return;
  WiFi.mode(WIFI_AP_STA);
  // Keep the AP on the router's channel so starting it does not drop the phone.
  int channel = WiFi.status() == WL_CONNECTED ? WiFi.channel() : 1;
  WiFi.softAP(AP_SSID, AP_PASS, channel);
  apModeActive = true;
  apStopRequested = false;
  Serial.print("[PROV] AP started: ");
  Serial.print(AP_SSID);
  Serial.print(" | IP: ");
  Serial.println(WiFi.softAPIP());
}

void stopProvisioningAP() {
  if (!apModeActive) return;
  WiFi.softAPdisconnect(true);
  WiFi.mode(WIFI_STA);
  apModeActive = false;
  apStopRequested = false;
  lcd.clear();
  Serial.println("[PROV] AP stopped");
}

bool connectToSavedWifi(int maxAttempts = 20) {
  if (savedSsid.length() == 0) return false;

  WiFi.begin(savedSsid.c_str(), savedPass.c_str());
  int attempts = 0;
  while (WiFi.status() != WL_CONNECTED && attempts < maxAttempts) {
    delay(500);
    Serial.print(".");
    attempts++;
  }
  Serial.println();

  if (WiFi.status() == WL_CONNECTED) {
    isWifiConnected = true;
    Serial.print("[WiFi] Connected! IP: ");
    Serial.println(WiFi.localIP());
    configTime(gmtOffset_sec, daylightOffset_sec, ntpServer.c_str());
    return true;
  }

  isWifiConnected = false;
  Serial.println("[WiFi] Connection failed.");
  return false;
}

void handlePairEndpoint() {
  if (!apModeActive) {
    server.send(403, "application/json", "{\"ok\":false,\"error\":\"Pairing AP is off\"}");
    return;
  }
  String code = server.arg("code");
  if (code == deviceCode) {
    server.send(200, "application/json", "{\"ok\":true,\"message\":\"Device code verified\"}");
  } else {
    server.send(401, "application/json", "{\"ok\":false,\"error\":\"Invalid device code\"}");
  }
}

void handleStatusEndpoint() {
  String ip = isWifiConnected ? WiFi.localIP().toString() : "";
  server.send(200, "application/json",
              "{\"ok\":true,\"connected\":" + String(isWifiConnected ? "true" : "false") + ",\"ip\":\"" + ip + "\"}");
}

void handleProvisionEndpoint() {
  if (!apModeActive) {
    server.send(403, "application/json", "{\"ok\":false,\"error\":\"Pairing AP is off\"}");
    return;
  }
  String code = server.arg("code");
  String ssid = server.arg("ssid");
  String pass = server.arg("password");

  if (code != deviceCode) {
    server.send(401, "application/json", "{\"ok\":false,\"error\":\"Invalid device code\"}");
    return;
  }
  if (ssid.length() == 0) {
    server.send(400, "application/json", "{\"ok\":false,\"error\":\"SSID required\"}");
    return;
  }

  String oldSsid = savedSsid;
  String oldPass = savedPass;
  bool alreadyOnThisWifi = WiFi.status() == WL_CONNECTED && WiFi.SSID() == ssid && oldPass == pass;
  savedSsid = ssid;
  savedPass = pass;

  lcd.clear();
  lcd.setCursor(0, 0);
  lcd.print("Cai dat WiFi...");
  lcd.setCursor(0, 1);
  lcd.print(ssid.substring(0, 16));

  bool ok = alreadyOnThisWifi ? true : connectToSavedWifi(20);
  if (alreadyOnThisWifi) {
    isWifiConnected = true;
    Serial.println("[PROV] already on this Wi-Fi, skipping reconnect");
  }
  if (ok) {
    // Flush first: the phone is still associated with the AP when it reads this response.
    saveWifiToNVS(ssid, pass);
    playProvisionSuccessBeep();
    lcd.clear();
    lcd.setCursor(0, 0);
    lcd.print("WiFi OK! Beep!");
    lcd.setCursor(0, 1);
    lcd.print(WiFi.localIP().toString());
    server.send(200, "application/json",
                "{\"ok\":true,\"beep\":true,\"ip\":\"" + WiFi.localIP().toString() + "\"}");
    server.client().flush();
    Serial.println("[PROV] success reply sent");
    // AP stays up until the app calls /done, so /status can still recover a lost reply.
  } else {
    savedSsid = oldSsid;
    savedPass = oldPass;
    playWrongCardAlert();
    server.send(500, "application/json", "{\"ok\":false,\"error\":\"Could not join Wi-Fi\"}");
  }
}

void handleConfigEndpoint() {
  String code = server.arg("code");
  if (code != deviceCode) {
    server.send(401, "application/json", "{\"ok\":false,\"error\":\"Invalid device code\"}");
    return;
  }

  String host = server.arg("mqtt_host");
  String port = server.arg("mqtt_port");
  String ntp = server.arg("ntp_srv");
  int portNum = port.toInt();
  if (host.length() > 0 || (portNum > 0 && portNum <= 65535) || ntp.length() > 0) {
    prefs.begin("smarthome", false);
    if (host.length() > 0) {
      prefs.putString("mqtt_host", host);
      mqttHost = host;
    }
    if (portNum > 0 && portNum <= 65535) {
      prefs.putInt("mqtt_port", portNum);
      mqttPort = portNum;
    }
    if (ntp.length() > 0) {
      prefs.putString("ntp_srv", ntp);
      ntpServer = ntp;
    }
    prefs.end();
    mqttClient.disconnect();
    lastMqttReconnectMs = 0;
    configTime(gmtOffset_sec, daylightOffset_sec, ntpServer.c_str());
    server.send(200, "application/json", "{\"ok\":true}");
  } else {
    server.send(400, "application/json", "{\"ok\":false,\"error\":\"No valid config\"}");
  }
}

void handleDoneEndpoint() {
  // The app calls this only after it has the device IP; now the AP can go away.
  server.send(200, "application/json", "{\"ok\":true}");
  apStopRequested = true;
  apStopAt = millis() + 500;
}

void setupProvisioningServer() {
  server.on("/pair", HTTP_POST, handlePairEndpoint);
  server.on("/provision", HTTP_POST, handleProvisionEndpoint);
  server.on("/status", HTTP_GET, handleStatusEndpoint);
  server.on("/done", HTTP_POST, handleDoneEndpoint);
  server.on("/config", HTTP_POST, handleConfigEndpoint);
  server.begin();
}

void checkWiFiConnection() {
  server.handleClient();

  if (apStopRequested && apModeActive && (long)(millis() - apStopAt) >= 0) {
    stopProvisioningAP();
  }

  if (WiFi.status() == WL_CONNECTED) {
    if (!isWifiConnected) {
      isWifiConnected = true;
      Serial.println("[WiFi] Reconnected!");
      configTime(gmtOffset_sec, daylightOffset_sec, ntpServer.c_str());
    }
    return;
  }

  isWifiConnected = false;
  startProvisioningAP();

  if (savedSsid.length() > 0 && (millis() - lastWiFiCheckTime > WIFI_CHECK_INTERVAL)) {
    lastWiFiCheckTime = millis();
    Serial.println("[WiFi] Retrying saved Wi-Fi...");
    WiFi.begin(savedSsid.c_str(), savedPass.c_str());
  }
}

// ==========================================
// 7. SERVO DOOR LOCK LOGIC
// ==========================================
void unlockDoor(String source) {
  Serial.println("[LOCK] Mo chot cua tu: " + source);

  lcd.clear();
  lcd.setCursor(0, 0);
  lcd.print("MO CUA TRONG:");
  lcd.setCursor(0, 1);
  lcd.print(source);

  playBuzzerBeep(2000, 150);

  doorServo.write(90);
  lockState = UNLOCKED_WAIT_OPEN;
  doorOpenTimeoutTimer = millis();
}

void processDoorLockSystem() {
  int reedState = digitalRead(REED_PIN);

  switch (lockState) {
    case LOCKED:
      break;

    case UNLOCKED_WAIT_OPEN:
      if (reedState == HIGH) {
        lockState = UNLOCKED_WAIT_CLOSE;
        Serial.println("[LOCK] Cua da mo ra. Giu nguyen chot...");
      } else if (millis() - doorOpenTimeoutTimer >= OPEN_TIMEOUT) {
        doorServo.write(0);
        lockState = LOCKED;
        doorOpenTimeoutTimer = 0;

        playBuzzerBeep(1000, 100);
        lcd.clear();
        lcd.setCursor(0, 0);
        lcd.print("QUA THOI GIAN!");
        lcd.setCursor(0, 1);
        lcd.print("TU DONG KHOA LAI");
        delay(1500);
        lcd.clear();
      }
      break;

    case UNLOCKED_WAIT_CLOSE:
      if (reedState == LOW) {
        if (doorClosedTimer == 0) {
          doorClosedTimer = millis();
        } else if (millis() - doorClosedTimer >= LOCK_DELAY) {
          doorServo.write(0);
          lockState = LOCKED;
          doorClosedTimer = 0;

          playBuzzerBeep(1000, 100);
          lcd.clear();
        }
      } else {
        doorClosedTimer = 0;
      }
      break;
  }
}

void checkExitButton() {
  bool pressed = digitalRead(EXIT_BTN_PIN) == LOW;
  if (pressed && !exitWasPressed) exitPressedAt = millis();

  if (!pressed && exitWasPressed) {
    if (millis() - exitPressedAt >= 3000) {
      startProvisioningAP();
      playBuzzerBeep(1800, 150);
    } else if (lockState == LOCKED) {
      unlockDoor("NUT TRONG NHA");
    }
  }
  exitWasPressed = pressed;
}

// ==========================================
// 8. RFID AUTHENTICATION
// ==========================================
void checkRFID() {
  if (!rfid.PICC_IsNewCardPresent() || !rfid.PICC_ReadCardSerial()) return;

  String scannedUID = "";
  for (byte i = 0; i < rfid.uid.size; i++) {
    scannedUID += (rfid.uid.uidByte[i] < 0x10 ? "0" : "");
    scannedUID += String(rfid.uid.uidByte[i], HEX);
    if (i < rfid.uid.size - 1) scannedUID += " ";
  }
  scannedUID.toUpperCase();

  if (scannedUID == validUID) {
    if (lockState == LOCKED) {
      unlockDoor("RFID: " + scannedUID);
    }
  } else {
    lcd.clear();
    lcd.setCursor(0, 0);
    lcd.print("THE KHONG HOP LE");
    lcd.setCursor(0, 1);
    lcd.print("ID: " + scannedUID);
    playWrongCardAlert();
    delay(1500);
    lcd.clear();
  }

  rfid.PICC_HaltA();
  rfid.PCD_StopCrypto1();
}

// ==========================================
// 9. AUTOMATION & LCD DISPLAY
// ==========================================
void processAutomation() {
  float temp = dht.readTemperature();
  float hum = dht.readHumidity();
  int ldrVal = analogRead(LDR_PIN);
  int pirState = digitalRead(PIR_PIN);
  int reedState = digitalRead(REED_PIN);
  bool validTemp = !isnan(temp) && !isnan(hum);
  if (!validTemp) {
    temp = 0;
    hum = 0;
  }
  unsigned long now = millis();

  if (pirState == HIGH) lastMotionTime = now;
  bool hasPerson = (now - lastMotionTime < OFF_TIMEOUT);

  if (fanOverride && fanTimerEndMs > 0 && now >= fanTimerEndMs) {
    fanTimerEndMs = 0;
    fanManualOn = false;
    publishEvent("fan_timer_expired", "off");
  }
  if (lightOverride && lightTimerEndMs > 0 && now >= lightTimerEndMs) {
    lightTimerEndMs = 0;
    lightManualOn = false;
    publishEvent("light_timer_expired", "off");
  }

  bool isTimeNight = false;
  struct tm timeinfo;
  if (isWifiConnected && getLocalTime(&timeinfo)) {
    if (timeinfo.tm_hour >= 17 && timeinfo.tm_hour < 24) isTimeNight = true;
  }

  if (fanOverride) {
    setFanRelay(fanManualOn);
  } else if (hasPerson) {
    setFanRelay(validTemp && temp > 28.0);
  } else {
    setFanRelay(false);
  }

  bool isDarkByLDR = (ldrVal > 2000);
  bool shouldLight = isWifiConnected ? (isDarkByLDR || isTimeNight) : isDarkByLDR;
  if (lightOverride) {
    setLightRelay(lightManualOn);
  } else if (hasPerson) {
    setLightRelay(shouldLight);
  } else {
    setLightRelay(false);
  }

  publishTelemetry(temp, hum, ldrVal, hasPerson, reedState);

  if (apModeActive) {
    lcd.setCursor(0, 0);
    lcd.print("Pair SmartHome");
    lcd.setCursor(0, 1);
    lcd.print("Code:");
    lcd.print(deviceCode);
  } else if (lockState == LOCKED) {
    if (isWifiConnected) {
      unsigned long interval = showClockScreen ? 5000 : 15000;
      if (now - lastDisplayToggle > interval) {
        showClockScreen = !showClockScreen;
        lastDisplayToggle = now;
        lcd.clear();
      }
    } else {
      showClockScreen = false;
    }

    if (!showClockScreen) {
      lcd.setCursor(0, 0);
      lcd.print("T:");
      lcd.print((int)temp);
      lcd.print("C H:");
      lcd.print((int)hum);
      lcd.print("%          ");
      lcd.setCursor(0, 1);
      lcd.print("Cua:");
      lcd.print(reedState == LOW ? "D" : "M");
      lcd.print(" L:");
      lcd.print(map(ldrVal, 4095, 0, 0, 99));
      lcd.print(" P:");
      lcd.print(hasPerson ? "1" : "0");
    } else if (getLocalTime(&timeinfo)) {
      char timeStr[17];
      char dateStr[17];
      strftime(timeStr, sizeof(timeStr), "Gio:%H:%M:%S", &timeinfo);
      strftime(dateStr, sizeof(dateStr), "Ngay:%d/%m/%Y", &timeinfo);
      lcd.setCursor(0, 0);
      lcd.print(timeStr);
      lcd.setCursor(0, 1);
      lcd.print(dateStr);
    }
  }
}

// ==========================================
// 10. SETUP & LOOP
// ==========================================
void setup() {
  Serial.begin(115200);
  delay(500);
  Serial.println();
  Serial.println("=== SmartHome boot ===");
  Serial.print("Reset reason: ");
  Serial.println((int)esp_reset_reason());

  pinMode(PIR_PIN, INPUT);
  pinMode(LDR_PIN, INPUT);
  pinMode(REED_PIN, INPUT_PULLUP);
  pinMode(EXIT_BTN_PIN, INPUT_PULLUP);

  pinMode(BUZZER_PIN, OUTPUT);
  pinMode(RELAY_FAN, OUTPUT);
  pinMode(RELAY_LIGHT, OUTPUT);

  setFanRelay(false);
  setLightRelay(false);
  digitalWrite(BUZZER_PIN, LOW);
  Serial.println("[BOOT] GPIO ready");

  lcd.init();
  lcd.backlight();
  Serial.println("[BOOT] LCD ready");

  dht.begin();
  doorServo.setPeriodHertz(50);
  doorServo.attach(SERVO_PIN, 500, 2400);
  doorServo.write(0);
  Serial.println("[BOOT] DHT/servo ready");

  SPI.begin();
  rfid.PCD_Init();
  Serial.println("[BOOT] RFID ready");

  loadConfigFromNVS();
  loadOrCreateDeviceCode();
  if (mqttHost.length() > 0) mqttClient.setServer(mqttHost.c_str(), mqttPort);
  mqttClient.setCallback(mqttCallback);
  Serial.println(mqttHost.length() > 0 ? "[BOOT] MQTT configured" : "[BOOT] MQTT off until Settings saves a broker");

  lcd.setCursor(0, 0);
  lcd.print("SmartHome Boot");
  if (savedSsid.length() > 0) {
    lcd.setCursor(0, 1);
    lcd.print("Ket noi WiFi...");
    connectToSavedWifi(20);
  }

  if (!isWifiConnected) {
    startProvisioningAP();
    lcd.setCursor(0, 1);
    lcd.print("AP:SmartHome_Set");
  }

  // lwIP must be initialized before WebServer::begin() opens its socket.
  setupProvisioningServer();
  Serial.println("[BOOT] HTTP ready");

  delay(1500);
  lcd.clear();
  lastMotionTime = millis();
  Serial.println("[BOOT] setup done");
}

void loop() {
  checkWiFiConnection();
  ensureMqttConnected();
  mqttClient.loop();
  checkRFID();
  checkExitButton();
  processDoorLockSystem();
  processAutomation();
}