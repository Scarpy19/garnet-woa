// Find OLED SCL with SDA fixed on GPIO10. Never touch GPIO18/19 (USB) or GPIO9 (OK/BOOT).
#include <Arduino.h>
#include <Wire.h>
const int scl[] = {0,1,2,3,4,5,6,7,8,20,21};
void setup() { Serial.begin(115200); delay(2000); }
void loop() {
  Serial.println("SCAN sda=10");
  for (int b : scl) {
    Wire.begin(10, b, 100000);
    for (int addr = 0x3C; addr <= 0x3D; addr++) {
      Wire.beginTransmission(addr);
      if (Wire.endTransmission() == 0) Serial.printf("FOUND sda=10 scl=%d addr=0x%02X\n", b, addr);
    }
    Wire.end();
  }
  Serial.println("DONE");
  delay(3000);
}
