# c64-eventclock

event clock for c64 system (C64-Uhr für VICE)

Uhr für den Commodore 64 mit großen Ziffern, Minuten-Ticker, blinkendem Doppelpunkt,
optionaler Laufschrift und Pixel-Verschiebung gegen Einbrennen.

## Ablauf

1. `Uhrzeit? Bitte eingeben:` → Uhrzeit als vier Ziffern (hhmm), ohne Enter.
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

## Technik

- Uhr: Ziffern aus 3x5-Vorlagen, jeder Bildpunkt als 2x2 Blöcke (6x10 Zeichen je Ziffer).
- Laufschrift: eigener Zeichensatz ab `$3000`, jeder Buchstabe aus 4 Zeichen (2x2),
  Zeichen: A-Z (Shift-Taste), a-z (ohne Shift), ! , ? - : ' ( ) & / . und Leerzeichen; keine Ziffern, keine Umlaute.
  Codes 1-26 = A-Z, 27-52 = a-z, 53-62 = Satzzeichen ! , ? - : ' ( ) & /, 63 = Punkt, 0 = Lücke. Zeichen 1 = voller Block für die Uhr.
- Texte liegen ab `$3800` im Speicher. Lücke: 1 Schritt = 12 Bilder (0,24 s), Abstand in Sekunden wird in Schritte umgerechnet.

## Stand

- Uhr, Eingabe und Minutenwechsel: im Simulator (py65) geprüft.
- Zeichensatz gegen ein Testmuster geprüft; das echte ROM-Bild noch nicht in VICE gesehen.
- Laufschrift und Texteingabe: im Simulator geprüft, in VICE noch nicht.
- Arbeiter-Animation: noch nicht umgesetzt.

## Lizenz

MIT, siehe [LICENSE](LICENSE).
