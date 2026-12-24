// Passive buzzer on pin 8 plays a scale.
const int buzzerPin = 8;
int notes[] = {262, 294, 330, 349, 392, 440, 494, 523};

void setup() {
  pinMode(buzzerPin, OUTPUT);
}

void loop() {
  for (int i = 0; i < 8; i++) {
    tone(buzzerPin, notes[i]);
    delay(250);
    noTone(buzzerPin);
    delay(50);
  }
  delay(1500);
}
