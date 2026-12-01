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
#include <time.h>

// ==========================================
// 1. SECRET DEVICE CODE & PROVISIONING AP
// ==========================================
const char* SECRET_DEVICE_CODE = "SH-482910"; // Match what Flutter verifies
const char* AP_SSID            = "SmartHome_Setup";
const char* AP_PASS            = "12345678";

const long  gmtOffset_sec      = 7 * 3600;     // UTC+7
const int   daylightOffset_sec = 0;

String savedSsid   = "";
String savedPass   = "";
String mqttHost    = "192.168.1.50";
int    mqttPort    = 1883;
String ntpServer   = "pool.ntp.org";

bool isWifiConnected = false;
bool apModeActive    = false;
unsigned long lastWiFiCheckTime = 0;
const unsigned long WIFI_CHECK_INTERVAL = 30000;

Preferences prefs;
WebServer server(80);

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
// 6. NVS STORAGE & PROVISIONING HTTP SERVER
// ==========================================
void loadConfigFromNVS() {
  prefs.begin("smarthome", true);
  savedSsid = prefs.getString("ssid", "");
  savedPass = prefs.getString("pass", "");
  mqttHost  = prefs.getString("mqtt_host", "192.168.1.50");
  mqttPort  = prefs.getInt("mqtt_port", 1883);
  ntpServer = prefs.getString("ntp_srv", "pool.ntp.org");
  prefs.end();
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
  WiFi.softAP(AP_SSID, AP_PASS);
  apModeActive = true;
  Serial.print("[PROV] AP started: ");
  Serial.print(AP_SSID);
  Serial.print(" | IP: ");
  Serial.println(WiFi.softAPIP());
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
  String code = server.arg("code");
  if (code == SECRET_DEVICE_CODE) {
    server.send(200, "application/json", "{\"ok\":true,\"message\":\"Device code verified\"}");
  } else {
    server.send(401, "application/json", "{\"ok\":false,\"error\":\"Invalid device code\"}");
  }
}

void handleProvisionEndpoint() {
  String code = server.arg("code");
  String ssid = server.arg("ssid");
  String pass = server.arg("password");

  if (code != SECRET_DEVICE_CODE) {
    server.send(401, "application/json", "{\"ok\":false,\"error\":\"Invalid device code\"}");
    return;
  }
  if (ssid.length() == 0) {
    server.send(400, "application/json", "{\"ok\":false,\"error\":\"SSID required\"}");
    return;
  }

  saveWifiToNVS(ssid, pass);

  lcd.clear();
  lcd.setCursor(0, 0);
  lcd.print("Cai dat WiFi...");
  lcd.setCursor(0, 1);
  lcd.print(ssid.substring(0, 16));

  bool ok = connectToSavedWifi(20);
  if (ok) {
    playProvisionSuccessBeep();
    lcd.clear();
    lcd.setCursor(0, 0);
    lcd.print("WiFi OK! Beep!");
    lcd.setCursor(0, 1);
    lcd.print(WiFi.localIP().toString());
    server.send(200, "application/json",
                "{\"ok\":true,\"beep\":true,\"ip\":\"" + WiFi.localIP().toString() + "\"}");
  } else {
    playWrongCardAlert();
    server.send(500, "application/json", "{\"ok\":false,\"error\":\"Could not join Wi-Fi\"}");
  }
}

void setupProvisioningServer() {
  server.on("/pair", HTTP_POST, handlePairEndpoint);
  server.on("/provision", HTTP_POST, handleProvisionEndpoint);
  server.begin();
}

void checkWiFiConnection() {
  server.handleClient();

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
  if (digitalRead(EXIT_BTN_PIN) == LOW) {
    if (lockState == LOCKED) {
      unlockDoor("NUT TRONG NHA");
    }
  }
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

  if (isnan(temp) || isnan(hum)) return;

  if (pirState == HIGH) {
    lastMotionTime = millis();
  }

  bool hasPerson = (millis() - lastMotionTime < OFF_TIMEOUT);

  bool isTimeNight = false;
  struct tm timeinfo;
  if (isWifiConnected && getLocalTime(&timeinfo)) {
    if (timeinfo.tm_hour >= 17 && timeinfo.tm_hour < 24) {
      isTimeNight = true;
    }
  }

  if (hasPerson) {
    digitalWrite(RELAY_FAN, (temp > 28.0) ? RELAY_ON : RELAY_OFF);
    bool isDarkByLDR = (ldrVal > 2000);
    bool shouldLight = isWifiConnected ? (isDarkByLDR || isTimeNight) : isDarkByLDR;
    digitalWrite(RELAY_LIGHT, shouldLight ? RELAY_ON : RELAY_OFF);
  } else {
    digitalWrite(RELAY_FAN, RELAY_OFF);
    digitalWrite(RELAY_LIGHT, RELAY_OFF);
  }

  if (lockState == LOCKED) {
    if (isWifiConnected) {
      unsigned long interval = showClockScreen ? 5000 : 15000;
      if (millis() - lastDisplayToggle > interval) {
        showClockScreen = !showClockScreen;
        lastDisplayToggle = millis();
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

  pinMode(PIR_PIN, INPUT);
  pinMode(LDR_PIN, INPUT);
  pinMode(REED_PIN, INPUT_PULLUP);
  pinMode(EXIT_BTN_PIN, INPUT_PULLUP);

  pinMode(BUZZER_PIN, OUTPUT);
  pinMode(RELAY_FAN, OUTPUT);
  pinMode(RELAY_LIGHT, OUTPUT);

  digitalWrite(RELAY_FAN, RELAY_OFF);
  digitalWrite(RELAY_LIGHT, RELAY_OFF);
  digitalWrite(BUZZER_PIN, LOW);

  lcd.init();
  lcd.backlight();

  dht.begin();
  doorServo.setPeriodHertz(50);
  doorServo.attach(SERVO_PIN, 500, 2400);
  doorServo.write(0);

  SPI.begin();
  rfid.PCD_Init();

  loadConfigFromNVS();
  setupProvisioningServer();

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

  delay(1500);
  lcd.clear();
  lastMotionTime = millis();
}

void loop() {
  checkWiFiConnection();
  checkRFID();
  checkExitButton();
  processDoorLockSystem();
  processAutomation();
}