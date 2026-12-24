// Blink: LED with a series resistor from pin 13 to GND.
const int ledPin = 13;

void setup() {
  pinMode(ledPin, OUTPUT);
  Serial.begin(9600);
  Serial.println("System Started");
}

void loop() {
  digitalWrite(ledPin, HIGH);
  Serial.println("LED on");
  delay(1000);
  digitalWrite(ledPin, LOW);
  Serial.println("LED off");
  delay(1000);
}
