// Potentiometer on A0 dims an LED on the PWM pin 9.
const int potPin = A0;
const int ledPin = 9;

void setup() {
  pinMode(ledPin, OUTPUT);
  Serial.begin(9600);
}

void loop() {
  int raw = analogRead(potPin);
  float volts = raw * 5.0 / 1023.0;
  analogWrite(ledPin, raw / 4);
  Serial.print("Voltage: ");
  Serial.println(volts, 2);
  delay(100);
}
