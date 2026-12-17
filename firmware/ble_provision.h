#pragma once
// ===== CÀI WIFI QUA BLUETOOTH =====
// App gửi 1 gói: "ORB1\n<ssid>\n<mật khẩu>\n<mã sản phẩm>" vào characteristic bên dưới.
// BLE chỉ chạy trong 5 phút đầu sau khi cấp nguồn (hoặc cho tới khi quả cầu được cài xong),
// muốn cài lại thì tắt/bật nguồn quả cầu rồi dùng app.
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <Preferences.h>

#define ORB_SVC_UUID "7d1a0001-5a3c-4f6e-9a21-0b0d0c0e0f01"
#define ORB_CHR_UUID "7d1a0002-5a3c-4f6e-9a21-0b0d0c0e0f01"
#define ORB_BLE_WINDOW_MS 300000UL

static volatile bool orbCfgDirty = false;
static bool orbBleOn = false;
static unsigned long orbBleStart = 0;
static char orbBleName[20] = "";

// Chỉ giữ A-Z 0-9 _ - (giống normalizeCode trên web) để không chèn được ký tự lạ vào URL.
static String orbSanitizeCode(const String &s) {
  String o;
  for (size_t i = 0; i < s.length(); ++i) {
    char c = toupper(s[i]);
    if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '_') o += c;
  }
  return o;
}

class OrbCfgCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override {
    String v = c->getValue().c_str();   // dùng được cho cả core 2.x (std::string) và 3.x (String)
    if (!v.startsWith("ORB1\n")) return;
    int a = v.indexOf('\n');
    int b = v.indexOf('\n', a + 1);
    int d = v.indexOf('\n', b + 1);
    if (b < 0 || d < 0) return;
    String ssid = v.substring(a + 1, b);
    String pass = v.substring(b + 1, d);
    String code = orbSanitizeCode(v.substring(d + 1));
    if (ssid.length() == 0 || ssid.length() > 32 || pass.length() > 64 || code.length() < 3) return;
    Preferences p;
    p.begin("orb", false);
    p.putString("ssid", ssid);
    p.putString("pass", pass);
    p.putString("code", code);
    p.end();
    orbCfgDirty = true;
  }
};

static void orbBleBegin() {
  uint16_t id = (uint16_t)(ESP.getEfuseMac() >> 32);
  snprintf(orbBleName, sizeof(orbBleName), "MemoryOrb-%04X", id);
  BLEDevice::init(orbBleName);
  BLEServer *srv = BLEDevice::createServer();
  BLEService *svc = srv->createService(ORB_SVC_UUID);
  BLECharacteristic *ch = svc->createCharacteristic(ORB_CHR_UUID, BLECharacteristic::PROPERTY_WRITE);
  ch->setCallbacks(new OrbCfgCallbacks());
  svc->start();
  BLEAdvertising *adv = BLEDevice::getAdvertising();
  adv->addServiceUUID(ORB_SVC_UUID);
  adv->setScanResponse(true);
  BLEDevice::startAdvertising();
  orbBleOn = true;
  orbBleStart = millis();
}

static void orbBleEnd() {
  if (!orbBleOn) return;
  BLEDevice::deinit(true);   // trả lại RAM cho WiFi/TLS
  orbBleOn = false;
}
