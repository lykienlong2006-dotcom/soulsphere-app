#pragma once
// ===== ĐỒNG BỘ VỚI SUPABASE CỦA WEB SOULSPHERE (bản 2) =====
// Dùng đúng bảng sphere_media / sphere_settings và bucket sphere-media của web.
// Cách dùng trong code chính:
//   1. Đổi `constexpr unsigned long imageDelayMs = 1500;` thành `unsigned long imageDelayMs = 1500;`
//   2. #include "cloud_sync.h" ngay sau dòng `bool pending() {...}`
//   3. Cuối setup() (kể cả nhánh return sớm khi không có thẻ nhớ) gọi cloudBegin();
//   4. Trong loop(), ngay sau dòng `if (total || hlen || pending()) { delay(1); return; }` gọi cloudSyncIfDue();
#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <Preferences.h>
#include "ble_provision.h"

// ---- CẤU HÌNH CHUNG (giống DEFAULT_CLOUD_CONFIG trên web) ----
#define SUPABASE_URL      "https://xxxxx.supabase.co"
#define SUPABASE_KEY      "ANON_PUBLIC_KEY"
#define SB_BUCKET         "sphere-media"
#define CLOUD_POLL_MS     60000UL          // cắm điện: 30000; chạy pin: 120000-300000
#define MAX_PHOTO_BYTES   (700UL * 1024)
#define MAX_VIDEO_BYTES   (4UL * 1024 * 1024)
#define MAX_NEW_PER_POLL  6                // số tệp tải tối đa mỗi lần hỏi
#define CLOUD_MAX_ROWS    100
// ---------------------------------------------------------------

struct CloudRow { String id, url; bool video, jpeg; uint32_t h; };
struct LocalCld { String name; uint32_t h; };

static String cfgSsid, cfgPass, cfgCode;
static unsigned long cloudNextPoll = 8000;
static const char *CLD_DIR = "/PHOTO";

static void cloudLoadConfig() {
  Preferences p;
  p.begin("orb", true);
  cfgSsid = p.getString("ssid", "");
  cfgPass = p.getString("pass", "");
  cfgCode = p.getString("code", "");
  unsigned long d = p.getULong("delay", 0);
  p.end();
  if (d >= 1500 && d <= 120000) imageDelayMs = d;
}

static uint32_t cloudHash(const String &s) {   // FNV-1a
  uint32_t h = 2166136261UL;
  for (size_t i = 0; i < s.length(); ++i) { h ^= (uint8_t)s[i]; h *= 16777619UL; }
  return h;
}

static String jsonStr(const String &o, const char *key) {
  String k = String("\"") + key + "\":\"";
  int a = o.indexOf(k);
  if (a < 0) return "";
  a += k.length();
  int b = o.indexOf('"', a);
  return b < 0 ? "" : o.substring(a, b);
}

static bool cloudWifiUp() {
  WiFi.mode(WIFI_STA);
  WiFi.setTxPower(WIFI_POWER_8_5dBm);   // nhiều board C3 SuperMini cần hạ công suất mới ổn định
  WiFi.setSleep(true);
  WiFi.begin(cfgSsid.c_str(), cfgPass.c_str());
  unsigned long t = millis();
  while (WiFi.status() != WL_CONNECTED && millis() - t < 12000) delay(100);
  return WiFi.status() == WL_CONNECTED;
}

static void cloudWifiDown() {
  WiFi.disconnect(true, false);
  WiFi.mode(WIFI_OFF);
}

// GET REST (có header apikey). Trả về HTTP code, nội dung vào `out`.
static int sbGet(WiFiClientSecure &client, const String &pathQuery, String &out) {
  HTTPClient http;
  http.setReuse(false);
  http.setTimeout(15000);
  if (!http.begin(client, String(SUPABASE_URL) + pathQuery)) return -1;
  http.addHeader("apikey", SUPABASE_KEY);
  http.addHeader("Authorization", "Bearer " SUPABASE_KEY);
  int code = http.GET();
  if (code == 200) out = http.getString();
  http.end();
  client.stop();
  return code;
}

// Tải 1 URL công khai về tempPath. Trả: 0 = OK, 404 = không có, -1 = lỗi khác.
static int sbDownload(WiFiClientSecure &client, const String &url, size_t maxBytes) {
  HTTPClient http;
  http.setReuse(false);
  http.setTimeout(15000);
  if (!http.begin(client, url)) return -1;
  int code = http.GET();
  int len = http.getSize();
  if (code == 404 || code == 400) { http.end(); client.stop(); return 404; }
  uint64_t freeBytes = media == &SD ? SD.totalBytes() - SD.usedBytes()
                                    : LittleFS.totalBytes() - LittleFS.usedBytes();
  if (code != 200 || len < 4 || (size_t)len > maxBytes || (uint64_t)len + 65536ULL > freeBytes) {
    http.end(); client.stop(); return -1;
  }
  if (media->exists(tempPath)) media->remove(tempPath);
  File f = media->open(tempPath, FILE_WRITE);
  if (!f) { http.end(); client.stop(); return -1; }
  WiFiClient *s = http.getStreamPtr();
  uint8_t buf[1024];
  int left = len;
  bool ok = true, first = true;
  unsigned long last = millis();
  while (left > 0 && millis() - last < 10000) {
    int a = s->available();
    if (a <= 0) { delay(5); continue; }
    int n = s->readBytes(buf, std::min(std::min(a, left), (int)sizeof(buf)));
    if (n <= 0) continue;
    if (first) {
      if (n < 2 || buf[0] != 0xFF || buf[1] != 0xD8) { ok = false; break; }   // JPG và MJPEG đều bắt đầu bằng FFD8
      first = false;
    }
    if (f.write(buf, n) != (size_t)n) { ok = false; break; }
    left -= n;
    last = millis();
  }
  http.end();
  client.stop();
  f.flush();
  f.close();
  if (!ok || left != 0) { media->remove(tempPath); return -1; }
  return 0;
}

static void parseRows(const String &body, std::vector<CloudRow> &rows) {
  int p = 0;
  while (rows.size() < CLOUD_MAX_ROWS) {
    int s = body.indexOf('{', p);
    if (s < 0) break;
    int e = body.indexOf('}', s);
    if (e < 0) break;
    String o = body.substring(s, e + 1);
    p = e + 1;
    CloudRow r;
    r.id = jsonStr(o, "id");
    if (!r.id.length()) continue;
    String mt = jsonStr(o, "mime_type");
    r.url = jsonStr(o, "public_url");
    r.video = mt.startsWith("video/");
    r.jpeg = (mt == "image/jpeg");
    r.h = cloudHash(r.id);
    rows.push_back(r);
  }
}

// Liệt kê tệp CLD_nnnn_hhhhhhhh.ext đã có trên thẻ nhớ.
static void listLocal(std::vector<LocalCld> &out) {
  File root = media->open(CLD_DIR);
  if (!root || !root.isDirectory()) return;
  while (true) {
    File e = root.openNextFile();
    if (!e) break;
    String n = e.name();
    n = n.substring(n.lastIndexOf('/') + 1);
    e.close();
    if (n.startsWith("CLD_") && n.length() > 17 && n[8] == '_')
      out.push_back({n, (uint32_t)strtoul(n.substring(9, 17).c_str(), nullptr, 16)});
  }
  root.close();
}

static void cloudSyncSettings(WiFiClientSecure &client) {
  String body;
  if (sbGet(client, "/rest/v1/sphere_settings?product_code=eq." + cfgCode + "&select=slide_duration&limit=1", body) != 200) return;
  int a = body.indexOf("\"slide_duration\":");
  if (a < 0) return;
  long v = atol(body.c_str() + a + 17);
  if (v < 1500) v = 1500;
  if (v > 120000) v = 120000;
  if ((unsigned long)v != imageDelayMs) {
    imageDelayMs = v;
    Preferences p;
    p.begin("orb", false);
    p.putULong("delay", (unsigned long)v);
    p.end();
  }
}

static bool cloudSyncMedia(WiFiClientSecure &client) {
  String body;
  int code = sbGet(client, "/rest/v1/sphere_media?product_code=eq." + cfgCode +
                           "&select=id,mime_type,public_url,sort_order&order=sort_order.asc,created_at.asc&limit=" +
                           String(CLOUD_MAX_ROWS), body);
  if (code != 200) return false;
  std::vector<CloudRow> rows;
  parseRows(body, rows);
  body = "";

  if (!media->exists(CLD_DIR)) media->mkdir(CLD_DIR);
  std::vector<LocalCld> local;
  listLocal(local);
  bool changed = false;

  // 1. Xoá tệp đã bị xoá trên cloud (web hoặc app).
  for (auto &l : local) {
    bool keep = false;
    for (auto &r : rows) if (r.h == l.h) { keep = true; break; }
    if (!keep) { media->remove(String(CLD_DIR) + "/" + l.name); l.h = 0; changed = true; }
  }

  // 2. Giữ đúng thứ tự (đổi tên) và 3. tải tệp mới.
  int downloads = 0;
  for (size_t i = 0; i < rows.size(); ++i) {
    const CloudRow &r = rows[i];
    char fn[40];
    snprintf(fn, sizeof(fn), "CLD_%04u_%08lx.%s", (unsigned)i, (unsigned long)r.h, r.video ? "mjpeg" : "jpg");
    String dest = String(CLD_DIR) + "/" + fn;

    bool found = false;
    for (auto &l : local) {
      if (l.h != r.h || l.h == 0) continue;
      found = true;
      if (l.name != fn) {
        media->rename(String(CLD_DIR) + "/" + l.name, dest);
        changed = true;
      }
      break;
    }
    if (found) continue;
    if (downloads >= MAX_NEW_PER_POLL || playlist.size() + 1 >= maxFiles) continue;

    // Ưu tiên bản nhỏ cho quả cầu: <code>/orb/<id>.jpg|mjpeg
    String variant = String(SUPABASE_URL "/storage/v1/object/public/" SB_BUCKET "/") + cfgCode + "/orb/" + r.id +
                     (r.video ? ".mjpeg" : ".jpg");
    int res = sbDownload(client, variant, r.video ? MAX_VIDEO_BYTES : MAX_PHOTO_BYTES);
    if (res == 404 && !r.video && r.jpeg && r.url.length())
      res = sbDownload(client, r.url, MAX_PHOTO_BYTES);   // dự phòng: ảnh gốc JPEG nhỏ
    if (res != 0) continue;                               // lỗi / chưa có bản cho quả cầu -> thử lại lần sau
    ++downloads;
    if (media->exists(dest)) media->remove(dest);
    if (media->rename(tempPath, dest)) { destination = dest; changed = true; }
    else media->remove(tempPath);
  }
  return changed;
}

void cloudBegin() {
  cloudLoadConfig();
  orbBleBegin();
  if (cfgCode.isEmpty()) {
    char msg[24];
    snprintf(msg, sizeof(msg), "Setup %s", orbBleName + 10);   // 4 ký tự cuối của tên BLE
    statusLine(msg);
  }
}

void cloudSyncIfDue() {
  if (orbBleOn && cfgCode.length() && millis() - orbBleStart > ORB_BLE_WINDOW_MS) orbBleEnd();
  if (orbCfgDirty) { orbCfgDirty = false; cloudLoadConfig(); cloudNextPoll = 0; }
  if (!ready || cfgCode.isEmpty() || cfgSsid.isEmpty() || millis() < cloudNextPoll) return;
  cloudNextPoll = millis() + CLOUD_POLL_MS;

  if (!cloudWifiUp()) { cloudWifiDown(); return; }
  WiFiClientSecure client;
  client.setInsecure();   // muốn chặt hơn: dùng client.setCACertBundle() với bundle của Supabase
  cloudSyncSettings(client);
  bool changed = cloudSyncMedia(client);
  cloudWifiDown();
  if (changed) rescan = true;
}
