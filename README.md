# Xplot

Entwicklungsstand **V30fixed7** · [Schraffuren, Monatsbereiche und Layout](lib/Xplot/README.md#v30fixed7)

[Einheiten, Ringe, Legendenfarben und synchronisierte Plotrahmen](lib/Xplot/README.md#synchronisierte-plotrahmen)

Xplot ist ein 2026 neu entstandenes System zum Erzeugen von Plots mit FHEM.

Es handelt sich hierbei um ein KI-Projekt in Zusammenarbeit mit dem LLM ChatGPT, das Ergebnis wurde einer vollständigen menschlichen Code-Überprüfung unterzogen und extensiv getestet.

Die Dokumentation findet sich im FHEM-Wiki (https://wiki.fhem.de/wiki/Kategorie:Xplot)

Zum Einstieg empfohlen

Erste Schritte mit Xplot https://wiki.fhem.de/wiki/Erste_Schritte_mit_Xplot

Konfigurationsbeispiel Gasverbrauch monatlich https://wiki.fhem.de/wiki/Konfigurationsbeispiel_Gasverbrauch_monatlich

Die genaue Beschreibung der Konfigurationsdateien findet sich im Artikel Xplot-Konfiguration, https://wiki.fhem.de/wiki/Xplot-Konfiguration wobei diverse Sektionen der Übersichtlichkeit halber in weitere eigene Artikel ausgelagert wurden. 

## Installation
Voraussetzung: Perl-Modul YAML::Tiny installieren (Debian/Ubuntu):
  
  sudo apt install libyaml-tiny-perl

Um Xplot manuell zu installieren, bitte in der FHEM-Kommandozeile eingeben

  update all https://raw.githubusercontent.com/pahenning/Xplot/main/controls_xplot.txt

Damit Xplot bei allen regulären Updates automatisch mit berücksichtigt wird, stattdessen eingeben

    update add https://raw.githubusercontent.com/pahenning/Xplot/main/controls_xplot.txt

Wichtig:
1. FHEM muss nach einem Update oder einer Neuinstallation neu gestartet werden, weil die Perl-Codes der Plot-Engine sonst nicht gelesen werden.
2. Das Holen der Daten und die Erzeugung von Plots aus FileLog-Devices werden durch das Attribut plotfork im zugehörigen FHEMWEB-Device gesteuert. Wird es auf 1 gesetzt, werden diese Aufgaben durch Kindprozesse durchgeführt, welche die FHEM-Hauptschleife nicht belasten. Bei plotfork 0 erfolgt die separate HTTP-Abfrage weiterhin, die Berechnung jedoch im Hauptprozess. Ohne explizites Attribut gelten die FHEMWEB-Standardeinstellungen.
3. Das Holen von Daten und die Erzeugung von Plots aus DbLog-Devices werden durch das Attribut plotfork im zugehörigen FHEMWEB-Device zwar beeinflusst, allerdings gelten hier andere Regeln. Siehe dazu den in der Dokumentation den Abschnitt https://wiki.fhem.de/wiki/Datenquellen_in_Xplot#Asynchroner_Datenbankzugriff
4. Um Xplots mit einem Mausklick aus FileLog-Devices erstellen zu können, ist derzeit noch (11.12.2026) ein gepatchtes Modul 92_FileLog.pm nötig. Außerdem muss die subroutine FileLog_analyzeData() den FHEM-Programmen zur Verfügung gestellt werden. Man findet diese Bestandteile hier: https://forum.fhem.de/index.php?topic=146022.0

## Definition eines Xplot-Devices

  define <name> Xplot [<xplot-Datei>]

Wird keine xplot-Datei angegeben, erzeugt das Xplot-System eine solche unter dem Devicenamen.

Xplot kann durch eine Analysefunktion für FileLog-Dateien auch aus diesen einen ersten Vorschlag für eine solche Konfigurationsdatei machen, siehe Punkt 4 oben. In diesem Fall lautet die Definition

define <name> Xplot FileLog <FileLog-Device>

Der erzeugte Plot weist in der linken oberen Rahmenecke einen kleinen Zwickel in Rahmenfarbe auf.
- Bewegt man die Maus darüber, erscheint der Link auf das FHEM-Device als Tooltip.
- Klickt man darauf, wird man auf die Detailseite des FHEM-Devices weitergeleitet

Bei der Definition eines Xplot-Devices kann eine vorhandene .xplot-Datei (ohne Dateiendung !) angegeben werden.

Mehrere Xplot-Devices können eine gemeinsame .xplot-Datei als template verwenden, siehe dazu die Dokumentation



## Git-Branches und Veröffentlichung

| Branch | Zweck |
| --- | --- |
| `develop` | Aktiver Entwicklungszweig; Änderungen und Tests vorbereiten. |
| `develop-dist` | Automatisch erzeugte FHEM-Testdistribution aus develop; keine manuellen Merges. |
| `develop-released` | Freigegebener Quellcode; übernimmt getestete Änderungen per Merge aus develop. |
| `main` | Automatisch erzeugte FHEM-Produktivdistribution aus develop-released; keine manuellen Merges. |

Die FHEM-Update-URLs bleiben unverändert: `main/controls_xplot.txt` für Produktivsysteme und `develop-dist/controls_xplot.txt` für Testsysteme.

## Regressionstests

GitHub Actions führt [die Tests](.github/workflows/regression.yml) bei jedem
Push auf `develop` und bei Pull Requests mit Ziel `develop` aus. Lokal im
Repository-Stamm unter Ubuntu 24.04 oder Debian gelten dieselben Schritte.

```bash
sudo apt-get update
sudo apt-get install -y --no-install-recommends nodejs perl libyaml-tiny-perl libxml-libxml-perl libimage-librsvg-perl
bash tools/test.sh
```

Der Testlauf benötigt Bash und eine vollständige Perl-Installation mit
`prove` (Test::Harness), Test::More und den Perl-Standardmodulen. YAML::Tiny
liest die Konfiguration. XML::LibXML aktiviert auch die sechs optionalen
XML-Prüfungen. Die Paketverwaltung installiert die benötigten Systembibliotheken
einschließlich libxml2. Image::LibRSVG rendert das Schraffurbeispiel als PNG.
Die Integrationstests simulieren die FHEM-Geräte und benötigen keinen laufenden FHEM-Server.

Das Skript setzt die Zeitzone auf UTC und führt alle `lib/Xplot/tests/test*.pl`
aus. Stand V30fixed7 sind dies 39 TAP-Skripte mit 806 Prüfungen einschließlich
113 Prüfungen in `test_v30fixed7.pl`. Anschließend laufen `test_bridge.pl`
und `test_filelog_adapter.pl` direkt mit Perl. Beide melden Fehler über den
Exitcode. Erst der Exitcode 0 des gesamten Skripts bestätigt den Erfolg.

Die zusätzlichen Tests in `test_features.pl` und `test_sync.pl` verwenden
denselben Runner. Der Komponententest `layout_sync.js` benötigt Node.js ab
Version 18 ohne npm-Pakete. Ohne Node.js überspringt TAP diese eine Prüfung.
GitHub Actions richtet Node.js 22 ein.
