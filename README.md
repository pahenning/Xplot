# Xplot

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

Danach das Archiv xplot_vXX.zip auspacken und Eigentümer der Xplot-Dateien setzen (FHEM-Dienstkonto üblicherweise `fhem`, Gruppe `dialout`):

  cd /opt/fhem
    
  sudo unzip -o /pfad/zur/xplot_vXX.zip
  
  sudo chown fhem:dialout FHEM/98_Xplot.pm
  
  sudo chown -R fhem:dialout lib/Xplot www/xplot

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
| `dist-develop` | Automatisch erzeugte FHEM-Testdistribution aus develop; keine manuellen Merges. |
| `develop-released` | Freigegebener Quellcode; übernimmt getestete Änderungen per Merge aus develop. |
| `main` | Automatisch erzeugte FHEM-Produktivdistribution aus develop-released; keine manuellen Merges. |

Die FHEM-Update-URLs bleiben unverändert: `main/controls_xplot.txt` für Produktivsysteme und `dist-develop/controls_xplot.txt` für Testsysteme.
