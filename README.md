# Bacheloroppgave-2206---Duct



Dette repositoriet inneholder Arduino-kode og MATLAB-skript som ble utviklet
og brukt i bacheloroppgaven vår.
Koden er utviklet som en del av bacheloroppgaven om utvikling og testing av en
lavkost sensorpakke for måling av atmosfæriske refraktivitetsprofiler.

Sensorpakken måler temperatur, lufttrykk og relativ luftfuktighet. Dataene lagres
på et microSD-kort og behandles videre i MATLAB for å beregne refraktivitet,
modifisert refraktivitet og høydeprofiler.


- Arduino – kode for innsamling og lagring av sensordata
- MATLAB – skript for behandling og visualisering av data


Arduino-koden lastes opp gjennom Arduino IDE. MATLAB-skriptene brukes til å
importere CSV og Excel-filer, beregne høyde og refraktivitet, og lage figurer.

Filbaner og filnavn kan måtte endres før skriptene kjøres.


Deler av koden ble utviklet med støtte fra kunstig intelligens. Koden ble
kontrollert manuelt, sammenlignet med teori og testet med faktiske måledata.

Zip-filen inneholder all data som er benyttet i prosjektet og MATLAB-script som lager oversiktlige figurer.
Filene i denne mappen er kun benyttet i etterarbeid for å produsere grafer. Hovedskriptet er benyttet til behandling av rådata.  


# Bruk av sensorpakken

## Før bruk

1. Lad batteriet via USB-tilkoblingen.
2. Sett inn et microSD-kort formatert som FAT32.
3. Kontroller at lokket, O-ringen, ledningene og opphengspunktene er hele.
4. Fest sensorpakken under dronen med omtrent fem meters oppheng.
5. La sensorpakken stå i omgivelsene en stund før målingen starter.

## Starte målingen

1. Sett av/på-bryteren i på-stilling.
2. Kontroller at sensorene leverer data, og at feilindikatoren ikke lyser.
3. Trykk på knappen for å starte loggingen.
4. Kontroller at loggeindikatoren viser at loggingen er aktiv. Et grønt lys, den er klar, to grønne, den logger. Et rødt noe er feil.
5. Vent noen sekunder før dronen tar av.

## Under flyvning

- Ikke åpne boksen eller koble fra batteriet mens loggingen pågår.
- Sørg for at sensorpakken henger fritt under dronen.
- Hold ønsket vertikal hastighet så stabil som mulig.

## Stoppe målingen

1. Land dronen.
2. Trykk på knappen for å stoppe loggingen.
3. Kontroller at loggeindikatoren slukkes eller viser at loggingen er avsluttet.
4. Sett av/på-bryteren i av-stilling.
5. Vent til systemet er slått av før microSD-kortet tas ut.

## Hente ut data

1. Åpne boksen etter at strømmen er slått av.
2. Ta ut microSD-kortet.
3. Kopier CSV-filene til en datamaskin.
4. Sett microSD-kortet tilbake i boksen etter kopiering.
