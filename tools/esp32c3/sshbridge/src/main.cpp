// ESP32-C3 SSH tunnel: Wi-Fi TCP :22 <-> USB-Serial-JTAG frames <-> host bridge <-> 127.0.0.1:22.
// Frame: A5 type ch lenLo lenHi data[len<=1024].
// Types: O open(ESP->host) D data C close P ping(host->ESP) W creds "ssid\0pass"(host->ESP) R reply(ESP->host).
// Pins: OLED SDA GPIO10, SCL GPIO0 (0x3C). Never touch GPIO9 (OK/BOOT) or GPIO18/19 (USB).
#include <Arduino.h>
#include <WiFi.h>
#include <lwip/sockets.h>
#include <errno.h>
#include <Preferences.h>
#include <U8g2lib.h>

#define NCH 4
#define MAXLEN 1024
#define LINK_TIMEOUT_MS 60000
#define RX_ACK_BYTES 512
#define WIFI_WRITE_TIMEOUT_MS 30000

U8G2_SSD1306_128X64_NONAME_F_HW_I2C oled(U8G2_R0, U8X8_PIN_NONE, 0, 10);
WiFiServer server(22);
WiFiClient cli[NCH];
bool used[NCH];
Preferences prefs;
String ssid;
uint32_t lastPing, upB, dnB;  // up = host->Wi-Fi, dn = Wi-Fi->host
uint16_t lastWrite;
uint8_t pendingBuf[NCH][MAXLEN];
uint16_t pendingLen[NCH];

// Parser state.
uint8_t hdr[5], pay[MAXLEN];
int hpos, ppos, plen;
uint16_t rxAckPending;

static bool linkUp() { return lastPing && millis() - lastPing < LINK_TIMEOUT_MS; }

// HWCDC drops bytes when its TX ring is full: only write whole frames that fit.
// waitMs > 0: wait for space (control frames must not be lost).
static bool sendFrame(uint8_t t, uint8_t ch, const uint8_t *d, uint16_t n, uint32_t waitMs = 1000) {
  uint32_t t0 = millis();
  while (Serial.availableForWrite() < n + 5) {
    if (millis() - t0 >= waitMs) return false;
    delay(1);
  }
  uint8_t packet[MAXLEN + 5] = {0xA5, t, ch, (uint8_t)n, (uint8_t)(n >> 8)};
  if (n) memcpy(packet + 5, d, n);
  size_t size = n + 5;
  if (size % 64 == 0) {
    return Serial.write(packet, size - 1) == size - 1 &&
           Serial.write(packet + size - 1, 1) == 1;
  }
  return Serial.write(packet, size) == size;
}

static void sendRxAck(bool force = false) {
  if (!rxAckPending || (!force && rxAckPending < RX_ACK_BYTES)) return;
  uint8_t d[2] = {(uint8_t)rxAckPending, (uint8_t)(rxAckPending >> 8)};
  if (sendFrame('A', 0xFE, d, sizeof d, 0)) rxAckPending = 0;  // else retry later, count kept
}

static void closeCh(int ch, bool notify) {
  cli[ch].stop();
  if (used[ch] && notify) sendFrame('C', ch, nullptr, 0);
  used[ch] = false;
  pendingLen[ch] = 0;
}

static void startWifi() {
  prefs.begin("net", true);
  ssid = prefs.getString("ssid", "");
  String pass = prefs.getString("pass", "");
  prefs.end();
  WiFi.disconnect(true);
  if (ssid.length()) {
    WiFi.setAutoReconnect(true);
    WiFi.begin(ssid.c_str(), pass.c_str());
  }
}

static void onFrame(uint8_t t, uint8_t ch, uint8_t *d, uint16_t n) {
  lastPing = millis();
  if (t == 'P') return;
  if (t == 'W') {
    size_t s = strnlen((char *)d, n);
    if (s == 0 || s >= n) { sendFrame('R', 0, (const uint8_t *)"ERR", 3); return; }
    prefs.begin("net", false);
    prefs.putString("ssid", String((char *)d).substring(0, s));
    prefs.putString("pass", String((char *)d + s + 1).substring(0, n - s - 1));
    prefs.end();
    sendFrame('R', 0, (const uint8_t *)"OK", 2);
    startWifi();
    return;
  }
  if (ch >= NCH || !used[ch]) return;
  if (t == 'D') {
    size_t off = 0;
    uint32_t deadline = millis() + WIFI_WRITE_TIMEOUT_MS;
    int fd = cli[ch].fd();
    // connected() becomes false after a peer half-closes its TX direction;
    // the opposite TCP direction must remain writable for the response.
    while (off < n && fd >= 0 && (int32_t)(deadline - millis()) > 0) {
      int sent = send(fd, d + off, n - off, MSG_DONTWAIT);
      if (sent > 0) off += sent;
      else if (sent < 0 && errno != EAGAIN && errno != EWOULDBLOCK) break;
      else delay(1);
    }
    lastWrite = off;
    if (off != n) { closeCh(ch, true); return; }
    upB += n;
  }
  else if (t == 'C') closeCh(ch, false);
}

static void pollSerial() {
  while (Serial.available()) {
    uint8_t b = Serial.read();
    rxAckPending++;
    if (rxAckPending >= RX_ACK_BYTES) sendRxAck();
    if (hpos < 5) {
      if (hpos == 0 && b != 0xA5) continue;
      hdr[hpos++] = b;
      if (hpos == 5) {
        plen = hdr[3] | (hdr[4] << 8);
        ppos = 0;
        if (plen > MAXLEN || !strchr("DCPW", hdr[1])) { hpos = 0; continue; }
        if (plen == 0) { onFrame(hdr[1], hdr[2], pay, 0); hpos = 0; }
      }
    } else {
      pay[ppos++] = b;
      if (ppos == plen) { onFrame(hdr[1], hdr[2], pay, plen); hpos = 0; }
    }
  }
  sendRxAck(true);  // release credit as soon as the USB RX queue drains
}

static void pollWifi() {
  WiFiClient c = server.accept();
  if (c) {
    int ch = -1;
    for (int i = 0; i < NCH; i++) if (!used[i]) { ch = i; break; }
    if (ch < 0 || !linkUp()) c.stop();
    else { c.setNoDelay(true); cli[ch] = c; used[ch] = true; pendingLen[ch] = 0; sendFrame('O', ch, nullptr, 0); }
  }
  for (int i = 0; i < NCH; i++) {
    if (!used[i]) continue;
    if (pendingLen[i]) {
      if (sendFrame('D', i, pendingBuf[i], pendingLen[i], 0)) {
        dnB += pendingLen[i];
        pendingLen[i] = 0;
      }
      continue;
    }
    int n = cli[i].available();
    int room = Serial.availableForWrite() - 5 - 64;  // keep room for control frames
    if (n > 0 && room > 0) {
      n = cli[i].read(pendingBuf[i], min(min(n, MAXLEN), room));
      if (n > 0) {
        pendingLen[i] = n;
        if (sendFrame('D', i, pendingBuf[i], pendingLen[i], 0)) {
          dnB += pendingLen[i];
          pendingLen[i] = 0;
        }
      }
    } else if (n == 0 && !cli[i].connected()) closeCh(i, true);
  }
  if (!linkUp()) for (int i = 0; i < NCH; i++) if (used[i]) closeCh(i, false);
}

static void drawOled() {
  static uint32_t last;
  if (millis() - last < 500) return;
  last = millis();
  char l[32];
  int ses = 0;
  for (int i = 0; i < NCH; i++) ses += used[i];
  oled.clearBuffer();
  oled.setFont(u8g2_font_6x10_tf);
  oled.drawStr(0, 9, "garnet SSH bridge");
  bool wl = WiFi.status() == WL_CONNECTED;
  snprintf(l, sizeof l, "WiFi %s", ssid.length() ? (wl ? ssid.c_str() : "conectando") : "sin config");
  oled.drawStr(0, 20, l);
  snprintf(l, sizeof l, "%s:22", wl ? WiFi.localIP().toString().c_str() : "-");
  oled.drawStr(0, 31, l);
  snprintf(l, sizeof l, "RSSI %d  Win %s", wl ? WiFi.RSSI() : 0, linkUp() ? "OK" : "--");
  oled.drawStr(0, 42, l);
  snprintf(l, sizeof l, "Sesiones %d/%d", ses, NCH);
  oled.drawStr(0, 53, l);
  snprintf(l, sizeof l, "up %luK dn %luK", (unsigned long)(upB >> 10), (unsigned long)(dnB >> 10));
  oled.drawStr(0, 64, l);
  oled.sendBuffer();
}

void setup() {
  Serial.setRxBufferSize(4096);
  Serial.setTxBufferSize(4096);
  Serial.setTxTimeoutMs(0);
  Serial.begin(115200);
  oled.begin();
  WiFi.mode(WIFI_STA);  // init lwIP before server.begin() (else netconn assert)
  startWifi();
  server.begin();
  server.setNoDelay(true);
}

void loop() {
  static uint32_t hb;
  if (millis() - hb > 2000) { hb = millis(); sendRxAck(true); String h = "hb " + WiFi.localIP().toString() + " st" + String(WiFi.status()) + " link" + String(linkUp()); sendFrame('R', 0xFF, (const uint8_t *)h.c_str(), h.length(), 0); }
  pollSerial();
  pollWifi();
  drawOled();
  delay(1);
}
