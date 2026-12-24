// Potentiometer on A0 sets the angle of a servo on pin 9.
// Power the servo from 5V, not from an I/O pin.
#include <Servo.h>

Servo arm;

void setup() {
  arm.attach(9);
  Serial.begin(9600);
}

void loop() {
  int raw = analogRead(A0);
  int angle = map(raw, 0, 1023, 0, 180);
  arm.write(angle);
  Serial.print("Angle: ");
  Serial.println(angle);
  delay(50);
}
