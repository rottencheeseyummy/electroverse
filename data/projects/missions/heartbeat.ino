// Heartbeat lamp of the test rack
const int ledPin = 13;

void setup() {
  pinMode(ledPin, OUTPUT);
  Serial.begin(9600);
}

void loop() {
  digitalWrite(ledPin, HIGH);
  Serial.println("beat");
  delay(400);
  digitalWrite(ledPin, LOW);
  delay(400);
}
