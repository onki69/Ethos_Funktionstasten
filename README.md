# FTaste – Touch-Funktionstasten für FrSky Ethos

Lua-Widget für die **FrSky X20S** (Ethos 26.x): bis zu 8 frei belegbare Touch-Tasten pro Bildschirmseite
für Sonderfunktionen wie Licht, Differentialsperre, Getriebe oder Seilwinde.

- Funktionsarten: **Ein/Aus** (−100/+100 %), **3-Stufen** (−100/0/+100 %), **Taster**
- je Zustand eigener **Text**, eigenes **Bild** und eigene **Farbe**
- Reihenfolge und Anordnung einstellbar
- Ausgabe über die Lua-Quellen **FTaste1 … FTaste16**
- automatische Speicherung sowie **Sichern/Wiederherstellen** als Textdatei

![Mitgelieferte Tastenbilder](docs/bilder_vorschau.png)

## Dateien auf der SD-Karte
Den Ordner `scripts/FTaste` aus diesem Repository nach `/scripts/` auf die SD-Karte kopieren:
```
/scripts/FTaste/main.lua
/scripts/FTaste/bilder/   (Tastenbilder)
/scripts/FTaste/daten/    (automatische Speicherung)
/scripts/FTaste/backup/   (Sicherungen)
```

## Installation
Nach dem Kopieren den Sender neu starten (oder die SD-Karte neu einlesen).

## Widget anlegen
1. Hauptbildschirm → Bildschirm/Seite bearbeiten → Layout „Vollbild“ (oder ein großes Feld) wählen.
2. Widget **„Funktionstasten“** zuweisen.
3. Widget-Einstellungen öffnen:
   - **Anzahl Tasten** (1–8), **Spalten** (Automatisch oder fest), **Vibration**
   - Je Taste: **Name**, **Position** (Reihenfolge), **Funktion** (Ein/Aus, 3-Stufen, Taster),
     **Ausgang** (Lua-Quelle FTaste1–FTaste16), **Startzustand**
   - Je Zustand (Z1, Z2, Z3): **Text**, **Bild**, **Farbe**
     – Z3 wird nur bei 3-Stufen verwendet
     – `|` im Text erzeugt einen Zeilenumbruch, z. B. `Diff|Sperre`
4. Mehr als 8 Tasten: weitere Bildschirmseite mit einem zweiten Widget anlegen
   (andere Ausgänge wählen).

| Funktion  | Z1      | Z2      | Z3      |
|-----------|---------|---------|---------|
| Ein/Aus   | −100 %  | +100 %  | –       |
| 3-Stufen  | −100 %  | 0 %     | +100 %  |
| Taster    | −100 %  | +100 % (solange gedrückt) | – |

## Ausgang auf einen RC-Kanal legen (einmalig pro Ausgang)
Lua-Skripte können in Ethos Kanäle nicht direkt schreiben – sie stellen **Lua-Quellen** bereit.
0. **Lua-Quellen im Modell aktivieren**: Modell bearbeiten → Seite **„Lua“** → für **jeden**
   benötigten Ausgang einen eigenen Eintrag hinzufügen und dort **FTaste1**, **FTaste2** … auswählen.
   Ethos stellt nur die Lua-Quellen im Mischer zur Auswahl, die hier eingetragen sind.
1. Modell → **Mischer** → neuer Mischer **„Freier Mischer“**.
2. **Quelle**: Kategorie *Lua* → **FTasteN** wählen.
3. **Ausgang/Kanal**: gewünschten RC-Kanal (z. B. CH9 für Licht).
4. Gewicht 100 %, Offset 0.

Prüfen im **Kanalmonitor**: Taste antippen → Kanal muss −100 % / 0 % / +100 % zeigen.
Sollte der Kanal nur einen Bruchteil (z. B. ±1 %) oder dauerhaft Vollausschlag zeigen,
in `main.lua` oben die Konstante `FULL` anpassen (1024 → 100).

## Automatische Speicherung
Jede Änderung in den Widget-Einstellungen wird sofort in einer Datei gespeichert:
`/scripts/FTaste/daten/<Modellname>_<Nr>.txt`. Die Nummer zählt die FTaste-Widgets
eines Modells in der Reihenfolge, in der Ethos sie lädt. Welche Datei zu einem Widget gehört,
steht in den Widget-Einstellungen unter **„Speicherdatei“**.
- Modell umbenennen → Datei in `daten/` ebenfalls umbenennen (oder vorher eine Sicherung anlegen).
- Zwei Modelle mit gleichem Namen teilen sich dieselben Dateien.

## Einstellungen sichern / wiederherstellen
In den Widget-Einstellungen, Bereich **„Sichern / Wiederherstellen“**:
- **Name der Sicherung**: Als Vorschlag steht dort der Modellname. Nur Buchstaben, Ziffern, `-` und `_` sind erlaubt.
- **Sichern**: schreibt `/scripts/FTaste/backup/<Name>.txt`.
- **Vorhandene Sicherungen**: Auswahl einer gespeicherten Sicherung. Der Name wird dabei übernommen.
- **Laden**: übernimmt alle Tasten-Einstellungen aus der Sicherung.
  Danach die Widget-Einstellungen verlassen, damit Ethos sie dauerhaft im Modell speichert.

Sicherungen sind einfache Textdateien. Du kannst sie am PC ansehen, kopieren oder bearbeiten.
So lässt sich eine Tastenbelegung auch auf ein anderes Modell oder eine andere Bildschirmseite übertragen.
Falls „Sichern“ einen Fehler meldet, den Ordner `/scripts/FTaste/backup/` auf der SD-Karte von Hand anlegen.

## Eigene Bilder
- PNG (mit Transparenz) oder BMP in `/scripts/FTaste/bilder/` ablegen.
- Empfehlung: quadratisch, 96–128 px, helles Motiv auf transparentem Grund.
- Beiliegend (19 Bilder):
  - Licht: `abblend`, `fern`, `nebel`, `tfl`, `such`, `rueck`, `ruecklicht`, `blaulicht`
  - Blinker: `links`, `rechts`, `warnblink`
  - Sperren: `Sperre_vorne_aus/ein`, `Sperre_hinten_aus/ein`
  - Winde: `winde_geben_aus/ein`, `Winde_holen_aus/ein`

## Hinweise
- Nach dem Einschalten stehen alle Tasten auf ihrem **Startzustand** (Sicherheit).
- Zwei Tasten auf demselben Ausgang überschreiben sich gegenseitig.
- Mit `NUM_OUT` (oben in `main.lua`) lässt sich die Anzahl der Lua-Quellen erhöhen.
