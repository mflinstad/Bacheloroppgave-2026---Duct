#include <Wire.h>
#include <SPI.h>
#include <SD.h>
#include <math.h>

#include <Adafruit_Sensor.h>
#include <Adafruit_SHT31.h>
#include <Adafruit_BME280.h>
#include <Adafruit_BMP3XX.h>

// =====================================================
// Adresser og pinner
// =====================================================

const uint8_t SHT35_I2C_ADDRESS  = 0x45;
const uint8_t BME280_I2C_ADDRESS = 0x76;

// Begge bruker samme SPI-buss:
// D8  = MOSI
// D9  = SCK
// D10 = MISO
//
// De skilles med hver sin CS-pin.
const uint8_t BMP388_CS_PIN = 3;
const uint8_t SD_CS_PIN     = 4;

// Momentanknapp kobles mellom D5 og GND.
const uint8_t START_SWITCH_PIN = 5;

// Statuslysdioder:
// D0 = rød feilindikator
// D1 = gul måleindikator
// D2 = grønt klarsignal
const uint8_t ERROR_LED_PIN     = 0;
const uint8_t MEASURING_LED_PIN = 1;
const uint8_t READY_LED_PIN     = 2;

// =====================================================
// Tidsinnstillinger
// =====================================================

// 250 ms = 4 målesett per sekund
const unsigned long SAMPLE_INTERVAL_MS = 250;

// Data tvinges fysisk ut til SD-kortet hvert 2. sekund
const unsigned long FLUSH_INTERVAL_MS = 2000;

// Debounce for mekanisk bryter
const unsigned long DEBOUNCE_TIME_MS = 50;

// Klarsignal etter 20 sekunder og minst 80 målesett.
const unsigned long READY_TIME_MS = 20000UL;
const uint32_t READY_SAMPLE_COUNT = 80;

// =====================================================
// Sensorobjekter
// =====================================================

Adafruit_SHT31 sht35;
Adafruit_BME280 bme280;
Adafruit_BMP3XX bmp388;

// =====================================================
// Sensor- og SD-status
// =====================================================

bool shtReady = false;
bool bmeReady = false;
bool bmpReady = false;
bool sdReady  = false;

// =====================================================
// Loggfil
// =====================================================

File logFile;

// RUN000.CSV + nullterminering får plass i 13 tegn.
char logFilename[13] = "";

bool loggingActive = false;
bool errorLatched = false;
bool readyAnnounced = false;

uint32_t sampleIndex = 0;

unsigned long loggingStartMs = 0;
unsigned long lastSampleMs   = 0;
unsigned long lastFlushMs    = 0;

// =====================================================
// Debounce-variabler
// =====================================================

bool lastRawSwitchState = HIGH;
bool stableSwitchState  = HIGH;
bool buttonPressEvent   = false;

unsigned long lastSwitchChangeMs = 0;

// =====================================================
// Funksjonsdeklarasjoner
// =====================================================

void initializeSensors();
bool initializeSD();

void updateSwitch();

bool startLogging();
void stopLogging();
bool createNewLogFile();

void takeAndStoreMeasurement();
void writeNumberOrNaN(double value, uint8_t decimals);

void printSystemStatus();
void updateStatusLEDs();

// =====================================================
// SETUP
// =====================================================

void setup() {
  pinMode(START_SWITCH_PIN, INPUT_PULLUP);

  pinMode(ERROR_LED_PIN, OUTPUT);
  pinMode(MEASURING_LED_PIN, OUTPUT);
  pinMode(READY_LED_PIN, OUTPUT);

  digitalWrite(ERROR_LED_PIN, LOW);
  digitalWrite(MEASURING_LED_PIN, LOW);
  digitalWrite(READY_LED_PIN, LOW);

  pinMode(BMP388_CS_PIN, OUTPUT);
  pinMode(SD_CS_PIN, OUTPUT);

  // Begge SPI-enhetene deaktiveres før bussen startes.
  digitalWrite(BMP388_CS_PIN, HIGH);
  digitalWrite(SD_CS_PIN, HIGH);

  pinMode(LED_BUILTIN, OUTPUT);
  digitalWrite(LED_BUILTIN, LOW);

  // Registrer bryterens faktiske tilstand ved oppstart.
  lastRawSwitchState = digitalRead(START_SWITCH_PIN);
  stableSwitchState = lastRawSwitchState;
  lastSwitchChangeMs = millis();

  Serial.begin(115200);

  unsigned long serialStartMs = millis();

  // Vent maksimalt fem sekunder på Serial Monitor.
  // Programmet fortsetter også uten PC.
  while (!Serial && millis() - serialStartMs < 5000) {
  }

  Serial.println();
  Serial.println("Starter datalogger...");

  Wire.begin();
  SPI.begin();

  initializeSensors();
  sdReady = initializeSD();

  printSystemStatus();

  // Vis rød LED dersom oppstarten fant en maskinvarefeil.
  errorLatched =
    !shtReady || !bmeReady || !bmpReady || !sdReady;

  updateStatusLEDs();

  Serial.println();
  Serial.println("Forste knappetrykk = start ny CSV-fil");
  Serial.println("Neste knappetrykk  = stopp og lukk filen");
}

// =====================================================
// LOOP
// =====================================================

void loop() {
  updateSwitch();

  // Et kort trykk veksler mellom start og stopp.
  if (buttonPressEvent) {
    buttonPressEvent = false;

    if (loggingActive) {
      stopLogging();
    } else if (!startLogging()) {
      errorLatched = true;
      updateStatusLEDs();

      Serial.println("Logging kunne ikke startes.");
      Serial.println("Trykk paa knappen for aa prove igjen.");
    }
  }

  if (!loggingActive) {
    updateStatusLEDs();
    return;
  }

  unsigned long now = millis();

  // Ny måling hvert 250. millisekund.
  if (now - lastSampleMs >= SAMPLE_INTERVAL_MS) {
    lastSampleMs = now;

    takeAndStoreMeasurement();
  }

  now = millis();

  // Tving buffrede data ut på kortet hvert andre sekund.
  if (now - lastFlushMs >= FLUSH_INTERVAL_MS) {
    if (logFile) {
      logFile.flush();
      Serial.println("SD flush");
    }

    lastFlushMs = now;
  }

  updateStatusLEDs();
}

// =====================================================
// INITIALISER SENSORER
// =====================================================

void initializeSensors() {
  Serial.println();
  Serial.println("Starter sensorer...");

  // ---------------------------
  // SHT35
  // ---------------------------

  shtReady = sht35.begin(SHT35_I2C_ADDRESS);

  if (shtReady) {
    sht35.heater(false);
    Serial.println("SHT35: funnet paa 0x45");
  } else {
    Serial.println("SHT35: IKKE funnet");
  }

  // ---------------------------
  // BME280
  // ---------------------------

  bmeReady = bme280.begin(BME280_I2C_ADDRESS, &Wire);

  if (bmeReady) {
    bme280.setSampling(
      Adafruit_BME280::MODE_FORCED,
      Adafruit_BME280::SAMPLING_X2,
      Adafruit_BME280::SAMPLING_X8,
      Adafruit_BME280::SAMPLING_X2,
      Adafruit_BME280::FILTER_OFF
    );

    Serial.println("BME280: funnet paa 0x76");
  } else {
    Serial.println("BME280: IKKE funnet");
  }

  // ---------------------------
  // BMP388
  // ---------------------------

  /*
    Nå brukes maskinvare-SPI.

    BMP388 og SD-kortet deler:
      D8  = MOSI
      D9  = SCK
      D10 = MISO

    BMP388 velges med D3.
    SD-kortet velges med D4.
  */

  bmpReady = bmp388.begin_SPI(BMP388_CS_PIN, &SPI);

  if (bmpReady) {
    bmp388.setTemperatureOversampling(
      BMP3_OVERSAMPLING_2X
    );

    bmp388.setPressureOversampling(
      BMP3_OVERSAMPLING_8X
    );

    bmp388.setIIRFilterCoeff(
      BMP3_IIR_FILTER_DISABLE
    );

    bmp388.setOutputDataRate(
      BMP3_ODR_25_HZ
    );

    Serial.println("BMP388: funnet med maskinvare-SPI");
  } else {
    Serial.println("BMP388: IKKE funnet");
  }
}

// =====================================================
// INITIALISER SD-KORT
// =====================================================

bool initializeSD() {
  Serial.println();
  Serial.println("Starter microSD...");

  // Pass på at BMP388 ikke er valgt mens SD starter.
  digitalWrite(BMP388_CS_PIN, HIGH);
  digitalWrite(SD_CS_PIN, HIGH);

  if (!SD.begin(SD_CS_PIN)) {
    Serial.println("microSD: IKKE funnet");
    Serial.println("Kontroller FAT32, kort og ledninger.");
    return false;
  }

  Serial.println("microSD: klart");
  return true;
}

// =====================================================
// BRYTER
// =====================================================

void updateSwitch() {
  bool rawState = digitalRead(START_SWITCH_PIN);
  unsigned long now = millis();

  if (rawState != lastRawSwitchState) {
    lastRawSwitchState = rawState;
    lastSwitchChangeMs = now;
  }

  if (now - lastSwitchChangeMs >= DEBOUNCE_TIME_MS &&
      rawState != stableSwitchState) {

    stableSwitchState = rawState;

    // INPUT_PULLUP betyr at LOW er et trykk:
    // knappen kobler D5 til GND.
    if (stableSwitchState == LOW) {
      buttonPressEvent = true;
    }
  }
}

// =====================================================
// START LOGGING
// =====================================================

bool startLogging() {
  Serial.println();
  Serial.println("Forsoker aa starte logging...");

  // Krev at alle sensorene fungerer.
  if (!shtReady || !bmeReady || !bmpReady) {
    Serial.println(
      "Kan ikke starte: minst en sensor mangler."
    );

    return false;
  }

  if (!sdReady) {
    Serial.println(
      "Kan ikke starte: SD-kortet er ikke klart."
    );

    return false;
  }

  if (!createNewLogFile()) {
    return false;
  }

  // Enkel header som MATLAB kan lese med readtable().
  logFile.println(
    "sample_index,"
    "elapsed_ms,"
    "sht35_temperature_c,"
    "sht35_rh_percent,"
    "bme280_temperature_c,"
    "bme280_rh_percent,"
    "bme280_pressure_pa,"
    "bmp388_temperature_c,"
    "bmp388_pressure_pa,"
    "sht35_ok,"
    "bme280_ok,"
    "bmp388_ok"
  );

  logFile.flush();

  sampleIndex = 0;

  loggingStartMs = millis();
  lastSampleMs = loggingStartMs;
  lastFlushMs = loggingStartMs;

  // En ny, vellykket måleserie nullstiller LED-feilstatus.
  errorLatched = false;
  readyAnnounced = false;
  loggingActive = true;

  digitalWrite(LED_BUILTIN, HIGH);
  updateStatusLEDs();

  Serial.print("Logging startet i ");
  Serial.println(logFilename);

  // Ta første måling med en gang.
  takeAndStoreMeasurement();

  return true;
}

// =====================================================
// STOPP LOGGING
// =====================================================

void stopLogging() {
  Serial.println();
  Serial.println("Stopper logging...");

  if (logFile) {
    logFile.flush();
    logFile.close();
  }

  loggingActive = false;

  digitalWrite(LED_BUILTIN, LOW);
  updateStatusLEDs();

  Serial.print("Filen er lagret og lukket: ");
  Serial.println(logFilename);
}

// =====================================================
// OPPRETT NY FIL
// =====================================================

bool createNewLogFile() {
  /*
    Leter etter første ledige filnavn:

      RUN000.CSV
      RUN001.CSV
      RUN002.CSV
      ...
      RUN999.CSV

    Eksisterende filer overskrives ikke.
  */

  for (uint16_t number = 0;
       number <= 999;
       number++) {

    snprintf(
      logFilename,
      sizeof(logFilename),
      "RUN%03u.CSV",
      static_cast<unsigned int>(number)
    );

    if (!SD.exists(logFilename)) {
      logFile = SD.open(logFilename, FILE_WRITE);

      if (!logFile) {
        Serial.print("Kunne ikke opprette ");
        Serial.println(logFilename);
        return false;
      }

      return true;
    }
  }

  Serial.println(
    "Ingen ledige filnavn fra RUN000 til RUN999."
  );

  return false;
}

// =====================================================
// TA OG LAGRE ÉN MÅLING
// =====================================================

void takeAndStoreMeasurement() {
  if (!logFile) {
    Serial.println("FEIL: Loggfilen er ikke aapen.");
    errorLatched = true;
    loggingActive = false;
    digitalWrite(LED_BUILTIN, LOW);
    updateStatusLEDs();
    return;
  }

  // Tid registreres ved starten av målesettet.
  uint32_t elapsedMs = millis() - loggingStartMs;

  // Standardverdier dersom en måling mislykkes.
  float shtTemperature = NAN;
  float shtHumidity = NAN;

  float bmeTemperature = NAN;
  float bmeHumidity = NAN;
  float bmePressure = NAN;

  double bmpTemperature = NAN;
  double bmpPressure = NAN;

  bool shtMeasurementOK = false;
  bool bmeMeasurementOK = false;
  bool bmpMeasurementOK = false;

  // ---------------------------
  // SHT35
  // ---------------------------

  if (shtReady) {
    shtMeasurementOK =
      sht35.readBoth(
        &shtTemperature,
        &shtHumidity
      );

    if (isnan(shtTemperature) ||
        isnan(shtHumidity)) {

      shtMeasurementOK = false;
    }
  }

  // ---------------------------
  // BME280
  // ---------------------------

  if (bmeReady) {
    bmeMeasurementOK =
      bme280.takeForcedMeasurement();

    if (bmeMeasurementOK) {
      bmeTemperature =
        bme280.readTemperature();

      bmeHumidity =
        bme280.readHumidity();

      bmePressure =
        bme280.readPressure();

      if (isnan(bmeTemperature) ||
          isnan(bmeHumidity) ||
          isnan(bmePressure)) {

        bmeMeasurementOK = false;
      }
    }
  }

  // ---------------------------
  // BMP388
  // ---------------------------

  if (bmpReady) {
    bmpMeasurementOK =
      bmp388.performReading();

    if (bmpMeasurementOK) {
      bmpTemperature = bmp388.temperature;
      bmpPressure = bmp388.pressure;

      if (isnan(bmpTemperature) ||
          isnan(bmpPressure)) {

        bmpMeasurementOK = false;
      }
    }
  }

  // Bruk sensorbibliotekenes eksisterende OK-signaler til
  // å styre rød LED. Selve måle- og lagringslogikken endres ikke.
  if (!shtMeasurementOK ||
      !bmeMeasurementOK ||
      !bmpMeasurementOK) {

    errorLatched = true;
  }

  // ---------------------------
  // Skriv CSV-rad
  // ---------------------------

  logFile.print(sampleIndex);
  logFile.print(',');

  logFile.print(elapsedMs);
  logFile.print(',');

  writeNumberOrNaN(shtTemperature, 3);
  logFile.print(',');

  writeNumberOrNaN(shtHumidity, 3);
  logFile.print(',');

  writeNumberOrNaN(bmeTemperature, 3);
  logFile.print(',');

  writeNumberOrNaN(bmeHumidity, 3);
  logFile.print(',');

  writeNumberOrNaN(bmePressure, 2);
  logFile.print(',');

  writeNumberOrNaN(bmpTemperature, 3);
  logFile.print(',');

  writeNumberOrNaN(bmpPressure, 2);
  logFile.print(',');

  logFile.print(shtMeasurementOK ? 1 : 0);
  logFile.print(',');

  logFile.print(bmeMeasurementOK ? 1 : 0);
  logFile.print(',');

  logFile.println(bmpMeasurementOK ? 1 : 0);

  sampleIndex++;

  // ---------------------------
  // Vis målingen på PC
  // ---------------------------

  if (Serial) {
    Serial.print("t=");
    Serial.print(elapsedMs);
    Serial.print(" ms, ");

    Serial.print("SHT=");
    Serial.print(shtTemperature, 2);
    Serial.print(" C, ");

    Serial.print("RH=");
    Serial.print(shtHumidity, 2);
    Serial.print(" %, ");

    Serial.print("BME P=");
    Serial.print(bmePressure, 2);
    Serial.print(" Pa, ");

    Serial.print("BMP P=");
    Serial.print(bmpPressure, 2);
    Serial.println(" Pa");
  }
}

// =====================================================
// SKRIV TALL ELLER NaN
// =====================================================

void writeNumberOrNaN(
  double value,
  uint8_t decimals
) {
  if (isnan(value)) {
    logFile.print("nan");
  } else {
    logFile.print(value, decimals);
  }
}

// =====================================================
// STATUSLYSDIODER
// =====================================================

void updateStatusLEDs() {
  bool ready =
    loggingActive &&
    !errorLatched &&
    millis() - loggingStartMs >= READY_TIME_MS &&
    sampleIndex >= READY_SAMPLE_COUNT;

  // Rød: programmet har registrert en feil.
  digitalWrite(
    ERROR_LED_PIN,
    errorLatched ? HIGH : LOW
  );

  // Gul: måling og logging pågår.
  digitalWrite(
    MEASURING_LED_PIN,
    loggingActive ? HIGH : LOW
  );

  // Grønn: minst 20 sekunder og 80 målesett uten feil.
  digitalWrite(
    READY_LED_PIN,
    ready ? HIGH : LOW
  );

  if (ready && !readyAnnounced) {
    Serial.println(
      "KLAR: 20 sekunder med logging er fullfort."
    );

    readyAnnounced = true;
  }
}

// =====================================================
// SYSTEMSTATUS
// =====================================================

void printSystemStatus() {
  Serial.println();
  Serial.println("Systemstatus:");

  Serial.print("SHT35:   ");
  Serial.println(shtReady ? "OK" : "FEIL");

  Serial.print("BME280:  ");
  Serial.println(bmeReady ? "OK" : "FEIL");

  Serial.print("BMP388:  ");
  Serial.println(bmpReady ? "OK" : "FEIL");

  Serial.print("microSD: ");
  Serial.println(sdReady ? "OK" : "FEIL");
}
