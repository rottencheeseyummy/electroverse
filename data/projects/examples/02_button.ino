// Button between pin 2 and GND, LED with a resistor on pin 13.
// The internal pull-up makes the input HIGH while the button is open.
const int buttonPin = 2;
const int ledPin = 13;
int lastState = HIGH;

void setup() {
  pinMode(buttonPin, INPUT_PULLUP);
  pinMode(ledPin, OUTPUT);
  Serial.begin(9600);
}

void loop() {
  int state = digitalRead(buttonPin);
  digitalWrite(ledPin, state == LOW ? HIGH : LOW);
  if (state != lastState) {
    Serial.println(state == LOW ? "pressed" : "released");
    lastState = state;
    delay(20);              // simple debounce
  }
}
