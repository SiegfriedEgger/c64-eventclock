# c64-eventclock

event clock for c64 system (C64-Uhr für VICE)

Uhr für den Commodore 64 mit großen Ziffern, Minuten-Ticker, blinkendem Doppelpunkt,
optionaler Laufschrift und Pixel-Verschiebung gegen Einbrennen.

## Ablauf

1. `Uhrzeit? Bitte eingeben:` → Uhrzeit als vier Ziffern (hhmm), ohne Enter.
   Mit der vierten Ziffer läuft die Zeit los, auch während der folgenden Eingaben.
   Unten am Bildschirm steht, womit die Uhr läuft (siehe Zeitbasis).
2. `Laufschrift? (j/n)`
3. Bei j: `Abstand zwischen den Texten` und `Return=3 Sekunden oder eingeben:` (1-2 Ziffern, max. 20, RETURN).
   Danach Text eingeben (`Text n - bitte eingeben:`), mit RETURN abschließen (max. 30 Zeichen je Text, DEL zum Korrigieren).
   Danach `Weiterer Text? (j/n)`, bis zu 10 Texte. Leerer Text mit RETURN = Eingabe beenden.
   Ohne jeden Text bleibt die Laufschrift aus.
4. Start: endloser Lauf. Die Texte laufen nacheinander von rechts nach links durch,
   mit der eingestellten Lücke dazwischen.

## Dateien

- `uhra.s`: Maschinencode-Version (ca65-Quelltext), Startadresse `$0810`
- `uhr.bas`: BASIC-Version (ältere Fassung, nur zum Vergleich)
- `c64uhr.cfg`: Speicherlayout für ld65
- `build.sh`: baut `UHR.prg` und `uhr.d64`

## Bauen

Benötigt `cc65` und die VICE-Tools (`c1541`):

```
sudo apt install cc65 vice
cd c64-uhr
./build.sh
```

## In VICE starten

`uhr.d64` über *Autostart disk image* laden. Der C64 hat keine Echtzeituhr,
die Zeit läuft ab der Eingabe weiter.

## Auf dem echten C64 starten

`uhr.d64` auf Diskette schreiben oder über SD2IEC, Pi1541, Ultimate o. ä. einbinden, dann:

```
LOAD"UHR",8
RUN
```

`UHR.prg` lässt sich auch direkt laden (Ladeadresse `$0801`, Start mit `RUN`).

## Zeitbasis

Die Uhr zählt mit der Echtzeituhr (TOD) der CIA 1. Deren Takt kommt aus der Netzfrequenz
(9 V Wechselspannung des Netzteils) und ist auf Dauer sehr genau.

- Beim Start misst das Programm mit den Timern der CIA 2, ob der TOD-Takt 50 oder 60 Hz hat,
  und stellt den Teiler der CIA passend ein (Bit 7 in `$DC0E`). Das Kernal stellt ihn nicht ein, nach dem
  Einschalten steht er auf 60 Hz. Am 50-Hz-Netz ginge die TOD-Uhr sonst falsch.
- Die Messung hängt nicht an der Videonorm. Die Uhr läuft auf PAL- und NTSC-Geräten richtig,
  auch wenn Gerät und Netzfrequenz nicht zusammenpassen.
- Kommt kein TOD-Takt (Netzteil ohne 9 V Wechselspannung, defekte CIA), zählt die Uhr ersatzweise
  mit der Jiffy-Uhr des Kernals (60 Hz aus dem CIA-Timer, quarzgenau).
- PAL oder NTSC wird an der Zahl der Rasterzeilen erkannt und bestimmt nur das Tempo der Laufschrift.

Anzeige während der Eingabe, Zeile 23 und 24: `Zeitbasis: TOD, Netz 50 Hz`, `TOD, Netz 60 Hz`
oder `Jiffy-Uhr (kein TOD-Takt)`, dazu `Video: PAL` oder `Video: NTSC`.

## Technik

- Uhr: Ziffern aus 3x5-Vorlagen, jeder Bildpunkt als 2x2 Blöcke (6x10 Zeichen je Ziffer).
- Laufschrift: eigener Zeichensatz ab `$3000`, jeder Buchstabe aus 4 Zeichen (2x2),
  Zeichen: A-Z (Shift-Taste), a-z (ohne Shift), ! , ? - : ' ( ) & / . und Leerzeichen; keine Ziffern, keine Umlaute.
  Codes 1-26 = A-Z, 27-52 = a-z, 53-62 = Satzzeichen ! , ? - : ' ( ) & /, 63 = Punkt, 0 = Lücke. Zeichen 1 = voller Block für die Uhr.
- Texte liegen ab `$3800` im Speicher. Lücke: 1 Schritt = 12 Bilder (0,24 s) bei PAL, 14 Bilder (0,23 s) bei NTSC, Abstand in Sekunden wird in Schritte umgerechnet.

## Stand

- Uhr, Eingabe, Zeichensatz, Laufschrift und Texteingabe: in VICE (x64sc 3.7.1) mit PAL und NTSC geprüft.
- Zeitbasis in VICE gegen den Zykluszähler gemessen: TOD mit 50 Hz (PAL) und 60 Hz (NTSC) sowie
  die Jiffy-Uhr als Ersatz, jeweils rund 30 Minuten, Abweichung höchstens 0,25 s (Messauflösung 0,1 s).
  Gerät und Netzfrequenz, die nicht zusammenpassen, lassen sich in VICE nicht nachstellen.
- Laden von Diskette (`LOAD"UHR",8`) und Wechsel über Mitternacht: in VICE geprüft.
- Auf echter Hardware noch nicht geprüft.
- Arbeiter-Animation: noch nicht umgesetzt.

## Lizenz

MIT, siehe [LICENSE](LICENSE).
