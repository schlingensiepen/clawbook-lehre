# Pflege: starten, aktualisieren, Daten behalten

Stand: 2026-12-23

Diese Anleitung beschreibt den Alltag mit clawbook.
Voraussetzung ist, dass die [Installation](installation.md)
einmal durchgelaufen ist. Begriffe wie Container, Image und
Volume erklärt der [Wegweiser](README.md#begriffe).
Meldungen des Verwaltungs-Skripts stehen hier wörtlich in
Anführungszeichen.

Inhalt:

1. [Täglich starten](#1-täglich-starten)
2. [Anhalten](#2-anhalten)
3. [Aktualisieren](#3-aktualisieren)
4. [Wo Ihre Daten liegen](#4-wo-ihre-daten-liegen)
5. [Sicherung schreiben („mitnehmen“)](#5-sicherung-schreiben-mitnehmen)
6. [Auf einen anderen Rechner umziehen](#6-auf-einen-anderen-rechner-umziehen)
7. [Importieren, wenn schon ein Home da ist](#7-importieren-wenn-schon-ein-home-da-ist)
8. [Zurücksetzen](#8-zurücksetzen)
9. [Auf Hochschul- und Poolrechnern](#9-auf-hochschul--und-poolrechnern)
10. [Status, SSH und Protokolle](#10-status-ssh-und-protokolle)
11. [Für Fortgeschrittene](#11-für-fortgeschrittene) — ohne
    Menü, mehrere clawbooks (Bücher), Rechnername, andere
    Image-Version, Testmodus, Mutagen
12. [Wenn etwas nicht geht](#wenn-etwas-nicht-geht)

Kurse und Technikpakete (Menüpunkt [11]) haben eine
eigene Seite: [Kurse und Technikpakete](kurse-und-pakete.md).

Alles läuft über denselben Befehl wie bei der Installation.
Er holt jedes Mal die aktuelle Fassung des
Verwaltungs-Skripts und zeigt dann ein Menü:

```powershell
irm https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/main/get-clawbook.ps1 | iex
```

Sobald Ihr Home-Volume existiert, sieht das Menü so aus.
In der Klammer steht der Zustand des Containers: „läuft“,
„angehalten“ oder „noch nicht angelegt“ — Letzteres ist
normal nach einem Zurücksetzen und heißt nicht, dass Ihre
Daten fehlen; die liegen im Volume.

```text
clawbook – was möchten Sie tun?
  (Container: angehalten)
  [1] starten und verbinden (Vorgabe)
  [2] auf das neueste Image aktualisieren
  [3] mitnehmen: Home als Sicherung speichern
  [4] aus einer Sicherung importieren
  [5] SSH für VS Code neu einrichten
  [6] Status anzeigen
  [7] anhalten
  [8] zurücksetzen (Home neu, vorher Sicherung)
  [9] VS Code starten
 [10] VSCodePacks einrichten
 [11] Kurse und Technikpakete
 [12] tmux-helper starten (tmux-Sitzungen als Tabs)
 [13] Buch wechseln oder neues Buch anlegen
  [0] beenden
Auswahl [1]
```

Achten Sie auf den Unterschied zwischen **[3] mitnehmen**
(schreibt eine Sicherung, ändert nichts) und **[4]
importieren** (ersetzt Ihr Home durch eine Sicherung).
Das Skript fragt bei [4] nach, bevor es etwas ersetzt.

Die Punkte [9] und [10] betreffen das eigene VS Code für
clawbook, die VSCodePacks; die
[Installation](installation.md), Abschnitt 5, erklärt
beide ausführlich. Punkt [11] öffnet das Menü für Kurse
und Technikpakete im Container; das beschreibt
[Kurse und Technikpakete](kurse-und-pakete.md). Punkt
[12] steht in der [Installation](installation.md),
Abschnitt 4. Punkt [13] brauchen Sie nur, wenn Sie auf
einem Rechner mehrere clawbooks nebeneinander führen
wollen (Abschnitt 11, „Mehrere clawbooks: Bücher“).

## 1. Täglich starten

1. PowerShell öffnen, den Befehl oben einfügen (Rechtsklick)
   und ausführen.
2. Enter drücken — das wählt **starten und verbinden**.
3. Warten, bis der grüne Kasten „clawbook läuft.“ erscheint.
   Das geht jetzt deutlich schneller als beim ersten Mal,
   meist unter einer Minute.
4. Verbinden wie gewohnt: in einem neuen PowerShell-Fenster
   `ssh clawbook` (es öffnet sich das clawbook-Menü; mit
   `0` kommen Sie in die Eingabezeile), oder `mstsc
   /v:localhost:3390` für den Bildschirm.

Für VS Code geht es noch kürzer: Menüpunkt **[9] VS Code
starten** startet den Container, falls nötig, und öffnet
dann VS Code; bei mehreren VSCodePacks fragt er vorher,
welches. Ohne PowerShell erledigt dasselbe der Eintrag
**„clawbook VS Code“** im Startmenü (bei Kursen
„clawbook VS Code – <Titel des Kurses>“).

Haben Sie im Container einen Kurs hinzugefügt oder
entfernt, gleicht **[1]** danach die VSCodePacks ab: Es
fragt, ob es ein fehlendes einrichten oder ein
überzähliges entfernen soll (siehe
[Kurse und Technikpakete](kurse-und-pakete.md),
Abschnitte 3 und 5).

**Nach dem Abmelden oder einem Neustart von Windows läuft
der Container nicht mehr** — WSL kann Container nicht von
selbst wieder starten. Deshalb beginnt jeder Arbeitstag mit
diesem Befehl (oder dem Startmenü-Eintrag). Ihre Daten
sind davon nicht betroffen; sie liegen im Home-Volume und
sind nach dem Start wieder da, samt Projekten und
Anmeldungen.

## 2. Anhalten

Menüpunkt **[7] anhalten** hält den Container an. Das ist
nicht nötig, bevor Sie Windows herunterfahren — aber
sinnvoll, wenn Sie Arbeitsspeicher brauchen oder der
Container länger nicht gebraucht wird. Laufende Programme
im Container (Agenten, Editor-Sitzungen) werden dabei
beendet; speichern Sie vorher. Ein Neustart geht wie in
Abschnitt 1.

## 3. Aktualisieren

Von Zeit zu Zeit gibt es ein neues Image mit neueren
Versionen der Werkzeuge. Die Werkzeuge im Container
aktualisieren sich absichtlich **nicht selbst**; so
arbeiten alle mit demselben, geprüften Stand. Die
Betreuung Ihrer Lehrveranstaltung sagt Ihnen, wann es
ein neues Image gibt.

**Vorher:**

1. Offene Dateien in VS Code speichern, laufende Agenten
   beenden (`/exit`), die SSH-Verbindung mit `exit`
   verlassen. Das Skript erinnert Sie noch einmal daran:
   „Laufende Programme im Container werden beendet.
   Speichern Sie offene Dateien und beenden Sie Agenten.“ und
   fragt „Jetzt aktualisieren? [J/n]“ — Enter bestätigt.
2. Eine Sicherung schreiben (Menüpunkt [3], Abschnitt 5).
   Beim Aktualisieren bleibt Ihr Home erhalten; eine
   Sicherung ist trotzdem ratsam und kostet nur ein paar
   Minuten.

**Dann** Menüpunkt **[2] auf das neueste Image
aktualisieren**. Das Skript zeigt seine Schritte als
„[1/4] …“ bis „[4/4] …“:

1. Es lädt die neueste Fassung des Images (wieder mehrere
   Gigabyte, mit Fortschrittsanzeige; nur die geänderten
   Teile werden wirklich übertragen). Nicht abbrechen,
   Fenster offen lassen.
2. Lief der Container, speichert es zuerst den Stand des
   Containers in Ihr Home — welche Image-Version und
   welche Kurse und Technikpakete installiert sind — und
   meldet „Stand gespeichert (~/.clawbook/stand.json im
   Home).“ Dann hält es den Container an und entfernt
   ihn.
3. Es legt den Container mit dem neuen Image neu an.
4. Es richtet SSH neu ein und zeigt den grünen Kasten.

**Danach kommen Ihre Kurse zurück.** Kurse und
Technikpakete liegen im Container, nicht im Home; der
neue Container hat sie zunächst nicht. Er spielt sie
deshalb nach dem Start **im Hintergrund** wieder ein,
nach dem gespeicherten Stand. Die Pakete kommen dabei
aus dem Paket-Cache in Ihrem Home; liegen dort alle,
geht das auch ohne Internet und dauert meist nur wenige
Minuten. Sie können sich
währenddessen schon mit `ssh clawbook` anmelden; bis die
Wiederherstellung fertig ist, fehlen im Container nur
noch die Werkzeuge der Kurse.

**[9] VS Code starten** und **[10]** warten darauf
höchstens 10 Minuten: „Im Container werden gerade die
Kurse und Technikpakete wiederhergestellt (nach einer
Aktualisierung oder einem Import). Ich warte, bis das
fertig ist – höchstens 10 Minuten.“ Eine beliebige Taste
bricht das Warten ab. Ist alles da, meldet das Skript
„Die Kurse und Technikpakete sind wiederhergestellt.“
Einzelheiten und was bei einem Fehler zu tun ist, stehen
in [Kurse und Technikpakete](kurse-und-pakete.md),
Abschnitt 7.

**Ihr Home bleibt dabei erhalten.** Grund: Die Werkzeuge
liegen im Image außerhalb von `/home/student`; Ihre
Projekte, Einstellungen und Anmeldungen liegen im
Home-Volume. Beim Aktualisieren wird nur der Container
ausgetauscht, das Volume wird unverändert wieder
eingehängt. Ihr SSH-Schlüssel bleibt derselbe; VS Code und
GitHub kennen ihn weiter.

Was **nicht** erhalten bleibt: alles, was Sie selbst
außerhalb des Home-Verzeichnisses installiert haben (zum
Beispiel mit `sudo apt install`). Nur Kurse und
Technikpakete aus dem clawbook-Menü stellt clawbook
wieder her. Installieren Sie eigene Pakete deshalb in
Ihr Home oder in Projekt-Umgebungen:
Python-Pakete in eine virtuelle Umgebung im Projekt
(`uv venv`), Node-Pakete mit `npm install` im
Projektordner.

Die VSCodePacks aktualisiert Menüpunkt [2] nicht mit;
dafür gibt es **[10]**, dann **[1]** (siehe
[Installation](installation.md), Abschnitt 5). Fehlen
nach einer Aktualisierung Erweiterungen in VS Code,
hilft derselbe Weg.

## 4. Wo Ihre Daten liegen

Alles, was Sie im Container anlegen oder einrichten, liegt
in `/home/student`, und dieses Verzeichnis liegt im
**Home-Volume** `clawbook-home`. Unter Windows ist das
Volume eine einzige große Datei (eine virtuelle Festplatte,
bis 100 GB), die WSL verwaltet. Ihre Projekte liegen darin
unter `~/source/<Bereich>/<Projekt>`, zum Beispiel das
Beispielprojekt `~/source/samples/primer`.

Deshalb sehen Sie Ihre Projekte **nicht als Ordner im
Windows-Explorer**. Das ist Absicht, aus zwei Gründen:

- **Tempo.** Im Volume sind Dateizugriffe aus dem
  Container um ein Vielfaches schneller als in einem
  eingebundenen Windows-Ordner — bei vielen kleinen
  Dateien (`node_modules`, Git) um den Faktor 100.
- **Rechte.** Linux-Programme brauchen Dateirechte, die
  Windows-Ordner nicht bieten; SSH zum Beispiel verweigert
  einen Schlüssel mit falschen Rechten.

Die Datei des Volumes sollten Sie **nicht selbst
kopieren**: Solange WSL läuft, ist sie gesperrt, und ein
Zurückkopieren scheitert. Zum Sichern und Mitnehmen gibt es
den Weg in Abschnitt 5.

Zugriff auf Ihre Dateien von Windows aus haben Sie über
**VS Code** (Menüpunkt [9], siehe
[Installation](installation.md), Abschnitt 5), über den
**Austauschordner**
`%USERPROFILE%\clawbook\standard\austausch` für
einzelne Dateien und — als Zusatz — über Mutagen
(Abschnitt 11).

Ebenfalls im Home liegen der **Stand**
(`~/.clawbook/stand.json`: welche Kurse und
Technikpakete installiert sind) und der **Paket-Cache**
(`~/.clawbook/apt`: die heruntergeladenen Pakete dieser
Kurse). Beides braucht clawbook, um Ihre Kurse nach
einer Aktualisierung oder einem Import wieder
einzuspielen (Abschnitt 3).

Nicht im Home-Volume liegen die VSCodePacks: Sie liegen
unter Windows in `%LOCALAPPDATA%\clawbook\vscode\` (je
VSCodePack ein Unterordner) und gehören deshalb auch
nicht zur Sicherung.

## 5. Sicherung schreiben („mitnehmen“)

Menüpunkt **[3] mitnehmen: Home als Sicherung speichern**:

1. Das Skript fragt zuerst, noch bevor es etwas ändert:

   ```text
   Wohin soll die Sicherung?
     [Enter] C:\Users\<ihr-name>\clawbook\standard\sicherungen
     [1] E:\ STICK (Wechsellaufwerk, 28,4 GB frei)
     [r] Liste neu laden (Stick gerade eingesteckt)
     [0] abbrechen
   Enter, Nummer oder Ordner (z. B. E:\clawbook)
   ```

   Enter nimmt den Sicherungsordner in Ihrem
   Windows-Profil, eine Nummer ein angestecktes
   Wechsellaufwerk (USB-Stick; die Sicherung kommt dort
   in den Ordner `clawbook`), oder Sie geben einen Ordner
   mit vollständigem Pfad ein, zum Beispiel
   `E:\clawbook`. Haben Sie den Stick erst jetzt
   eingesteckt, zeigt `r` die Liste neu. Mit `0` brechen
   Sie ab; das Skript meldet „Abgebrochen, keine
   Sicherung geschrieben.“ und ändert nichts.
2. Lief der Container, speichert das Skript den Stand
   des Containers (Image-Version, Kurse und
   Technikpakete) in Ihr Home und meldet „Stand gespeichert
   (~/.clawbook/stand.json im Home).“ So weiß die
   Sicherung später, aus welchem Stand sie stammt
   (Abschnitt 6).
3. Es hält den Container an, damit die Sicherung in sich
   stimmig ist. Speichern Sie also vorher offene Dateien
   und beenden Sie Agenten.
4. Es prüft, ob am Ziel genug Platz frei ist (etwas mehr
   als die Größe Ihres Homes) und ob das Laufwerk so
   große Dateien aufnimmt (ein Stick im Format FAT32
   fasst keine Datei ab 4 GB). Passt es nicht, meldet es
   das und startet den Container wieder.
5. Es schreibt Ihr komplettes Home in eine Datei
   `home-<datum>.tar`, zum Beispiel
   `home-2026-10-12-143012.tar` (Datum, Uhrzeit mit
   Sekunden) — ohne andere Wahl in den Sicherungsordner:

   ```text
   %USERPROFILE%\clawbook\standard\sicherungen\home-<datum>.tar
   ```

   Solange es schreibt, zeigt es alle fünf Sekunden
   einen Punkt — bei einem Home von einigen Gigabyte
   dauert das ein paar Minuten. Nicht abbrechen. Am Ende
   steht „Sicherung geschrieben: …“. Liegt die Datei in
   Ihrem Windows-Profil, erinnert das Skript daran, dass
   viele Poolrechner das Profil beim Abmelden löschen
   (Abschnitt 9).
6. Lief der Container vorher, startet das Skript ihn
   wieder — auch, wenn die Sicherung scheitert.
7. Liegen im Sicherungsordner in Ihrem Windows-Profil
   mehr als drei Sicherungen dieses Buchs (Abschnitt 11;
   ohne weitere Bücher: Ihres clawbooks), nennt das
   Skript die ältesten mit Namen, Datum und Größe und
   fragt „Die … ältesten löschen (die neuesten 3
   bleiben)? [j/N]“. Enter lässt alle liegen. Das gilt
   immer für diesen Ordner, auch wenn die neue Sicherung
   auf den Stick ging; auf dem Stick löscht das Skript
   nichts. Dateien, die Sie umbenannt haben (etwa
   `home-abgabe.tar`), und Sicherungen weggeworfener
   Bücher zählt es nicht mit und löscht sie nie.

Ein `.tar` ist ein Archiv, das Dateien samt ihren
Linux-Rechten enthält — deshalb dieses Format und nicht
ein einfaches Kopieren.

**Kurse machen die Sicherung größer.** Die Sicherung
enthält Ihr ganzes Home, also auch den Paket-Cache
(Abschnitt 4). Je installiertem Kurs kommt etwa die
Größe seines Downloads dazu: rund 0,8 GB für
`kurs-inf`, 1,7 GB für `kurs-swe`, 0,35 GB für
`kurs-iot` — und noch einmal etwa 6 GB, wenn Sie für
`kurs-iot` PlatformIO vorgeladen haben (`~/.platformio`).
Dafür kommen Ihre Kurse nach einem Import auf einem
anderen Rechner auch ohne Internet zurück. Wie viel der
Paket-Cache gerade belegt, zeigt im Container
`clawbook status` (Abschnitt 10).

**Die Sicherung enthält Ihre Anmeldungen bei allen
Werkzeugen, Ihren privaten SSH-Schlüssel und die
Schlüssel der Agenten-Ausstattung** (`~/.clawbook/secrets`,
bei Antigravity im Klartext in
`~/.gemini/config/mcp_config.json`, siehe
[Agenten-Ausstattung](agenten-ausstattung.md)). Wer die
Datei hat, kann in Ihrem Namen arbeiten. Behandeln Sie sie
wie ein Passwort: nicht per E-Mail verschicken, nicht in
einen geteilten Cloud-Ordner legen, nach dem Umzug auf dem
Zwischenspeicher löschen.

Sichern Sie regelmäßig — vor einer Aktualisierung, vor
Experimenten, am Ende einer Projektphase. Die Dateien sind
groß und sammeln sich an: Jede Sicherung, jeder Import und
jedes Zurücksetzen legt eine neue ab. Sie dürfen alle
löschen, die Sie nicht mehr brauchen; sicher ist es, die
jeweils neueste zu behalten und eine, die Sie als „guten
Stand“ kennen.

## 6. Auf einen anderen Rechner umziehen

Ihr ganzer Stand passt in eine Datei. So nehmen Sie ihn
mit, zum Beispiel vom Rechner im Pool nach Hause und
zurück. Auch auf Ihrem eigenen Windows-Rechner zu Hause
nehmen Sie denselben Befehl wie an der Hochschule — der
Weg mit Docker oder podman unter
[Eigener Rechner](privat/README.md) ist nur eine
Alternative für später.

1. Auf dem **alten** Rechner eine Sicherung schreiben
   (Abschnitt 5).
2. Die Datei `home-<datum>.tar` auf einen USB-Stick oder
   einen verschlüsselten Speicher kopieren (siehe Warnung
   in Abschnitt 5). Das Kopieren entfällt, wenn Sie in
   Schritt 1 bei „Wohin soll die Sicherung?“ gleich den
   Stick gewählt haben: Die Datei liegt dann dort im
   Ordner `clawbook`. Die Datei ist oft größer als 4 GB:
   Ein Stick im Format **FAT32** kann sie nicht
   aufnehmen. Nehmen Sie einen Stick mit **exFAT** oder
   **NTFS** (im Explorer: Rechtsklick auf den Stick →
   Eigenschaften zeigt das Format) und genug freiem Platz.
3. Auf dem **neuen** Rechner den Befehl von oben
   ausführen. WSL muss dort die Voraussetzungen erfüllen
   (siehe [Installation](installation.md), Abschnitt 1).
4. Im ersten Menü **[2] aus einer Sicherung importieren**
   wählen. Das Skript fragt „Nummer wählen oder den
   vollständigen Pfad zu einer Sicherung eingeben“. Geben
   Sie den **vollständigen Pfad** der Datei ein, zum
   Beispiel `E:\clawbook\home-2026-10-12-143012.tar`.
   Anführungszeichen (etwa vom Explorer-Befehl „Als Pfad
   kopieren“) stören nicht. Oder: die Datei vorher nach
   `%USERPROFILE%\clawbook\standard\sicherungen\` legen — den Ordner
   legt das Skript beim ersten Aufruf an, also einmal den
   Befehl ausführen, mit `0` beenden, Datei kopieren,
   Befehl erneut ausführen — dann erscheint sie in der
   Liste, und Sie geben ihre Nummer ein.
5. Das Skript prüft die Datei („[1/5] Prüfe die Sicherung
   …“) und zeigt, aus welchem Stand sie stammt:

   ```text
   Stand der Sicherung:
     Datum:    12.10.2026 14:30
     Build:    <Commit-Kennung des Images>
     Kurse:    kurs-inf
     Pakete:   clawbook-db-sqlite 0.8.0-1, clawbook-java 0.8.0-1, …
   ```

   „Datum“ ist der Zeitpunkt der Sicherung, „Build“ das
   Image, mit dem sie entstand, „Kurse“ die installierten
   Kurse, „Pakete“ alle Kurse und Technikpakete mit
   Version. So erkennen Sie, ob Sie die richtige Datei
   gewählt haben. Sicherungen aus früheren Versionen
   zeigen statt „Kurse“ die Zeile „Kennung“ (`clawbook`
   heißt: kein Kurs); noch ältere haben diese Angaben gar
   nicht. Dann fehlt der Block, und der Import läuft
   trotzdem.
6. Warten. Das Skript lädt das Image, legt ein neues
   Volume an, entpackt die Sicherung hinein (alle fünf
   Sekunden ein Punkt), startet den Container und richtet
   SSH mit dem Schlüssel aus der Sicherung ein — „[2/5]“
   bis „[5/5]“. Am Ende meldet es „Import geprüft:
   Schlüssel und ~/source sind da.“

Danach ist alles wie auf dem alten Rechner: Projekte,
Anmeldungen (auch bei GitHub), Einstellungen im Container.
Ihre Kurse spielt der Container nach dem Import im
Hintergrund wieder ein, wie nach einer Aktualisierung
(Abschnitt 3). Nur die VSCodePacks liegen unter Windows
und reisen nicht mit: Wählen Sie auf dem neuen Rechner
einmal **[10]** und dann **[1]**; das Skript richtet das
Grundpack und je Kurs ein VSCodePack ein. Es wartet
vorher, bis die Kurse wieder da sind.

## 7. Importieren, wenn schon ein Home da ist

Menüpunkt **[4] aus einer Sicherung importieren** gibt es
auch, wenn auf dem Rechner schon ein Home-Volume existiert —
etwa um zu einem früheren Stand zurückzukehren.

Das Skript prüft die Datei und zeigt ihren Stand wie in
Abschnitt 6. Dann fragt es: „Ihr jetziges Home wird durch
die Sicherung ersetzt. Es wird vorher automatisch
gesichert. Weiter? [j/N]“ — nur `j` setzt fort, Enter
bricht ab. Es **sichert dann zuerst automatisch das
vorhandene Home** (bei laufendem Container auch hier mit
„Stand gespeichert …“), bevor es das Volume ersetzt.
Sie verlieren also nichts; der alte Stand liegt danach
als weitere `home-<datum>.tar` im Sicherungsordner.
Der Rest läuft wie in Abschnitt 6.

**Wenn der Import fehlschlägt** (Datei beschädigt oder
keine clawbook-Sicherung): Das Skript nennt Ihnen die
automatische Sicherung, die es gerade geschrieben hat.
Den Befehl erneut ausführen, **[4]** wählen und diese
Datei nehmen — dann sind Sie wieder auf dem Stand von
vorher.

Weil der importierte Stand seinen eigenen
Container-Fingerabdruck mitbringt, vergisst das Skript den
bisher bekannten und lernt ihn beim nächsten Verbinden neu
— deshalb erscheint nach einem Import einmal die Meldung
„Permanently added …“, keine Warnung.

## 8. Zurücksetzen

Menüpunkt **[8] zurücksetzen (Home neu, vorher Sicherung)**
setzt den Container auf den Anfangszustand zurück: neues,
leeres Home, keine Anmeldungen, keine Projekte (nur wieder
das Beispielprojekt `samples/primer`), ein neuer
SSH-Schlüssel (das Skript ersetzt den Schlüssel unter
Windows gleich mit). Es fragt zur Sicherheit „Wirklich
zurücksetzen? Zum Bestätigen ‚ja' eingeben“ und schreibt
vorher eine Sicherung.

Auch Ihre Kurse sind danach nicht mehr installiert;
fügen Sie sie bei Bedarf mit **[11]** wieder hinzu
([Kurse und Technikpakete](kurse-und-pakete.md)). Die
VSCodePacks unter Windows bleiben; zu Kursen, die im
Container fehlen, fragt das Skript beim nächsten [1]
oder [9], ob es sie entfernen soll.

Nach dem Zurücksetzen gehen Sie das [Setup](setup/README.md)
der Werkzeuge erneut durch — oder Sie importieren später
wieder die Sicherung (Abschnitt 7). Beim ersten
`ssh clawbook` danach fragt der Container wieder nach der
GitHub-Anmeldung; dabei laden Sie auch den neuen
SSH-Schlüssel zu GitHub hoch. Den alten Eintrag können Sie
unter <https://github.com/settings/keys> löschen.

## 9. Auf Hochschul- und Poolrechnern

Auf Rechnern der Hochschule gelten oft Regeln, die Sie
nicht sehen: Manche setzen sich beim Abmelden oder über
Nacht zurück, manche legen Ihr Profil auf einem Server ab
und begrenzen seine Größe. clawbook legt seine Daten in
Ihrem Windows-Profil ab (das Volume mit mehreren Gigabyte,
die Sicherungen, der Schlüssel, das VSCodePack).

> **Gehen Sie davon aus, dass der Rechner nichts
> behält.** In vielen Pools wird Ihr Profil beim Abmelden
> gelöscht: Container, Home-Verzeichnis, Projekte und
> alle Anmeldungen sind dann weg — auch die Arbeit vom
> ersten Tag. Solange Sie es nicht besser wissen, gilt:
> **vor jedem Abmelden** eine Sicherung auf einen
> USB-Stick schreiben (Punkt 2), beim nächsten Mal
> importieren (Abschnitt 6, Punkt 4). Und unabhängig
> davon: Projekte committen und zu GitHub pushen.

Im Einzelnen:

1. **Prüfen Sie am zweiten Tag**, ob Ihr Stand noch da
   ist: Befehl ausführen, [1], `ssh clawbook`, nachsehen,
   ob `~/source` Ihre Projekte enthält. Wenn nicht, setzt
   sich der Rechner zurück — dann arbeiten Sie dort nur
   mit einer Sicherung auf einem **USB-Stick** (unten)
   und importieren sie jeden Tag neu (Abschnitt 6,
   Punkt 4). Ist der Stand noch da, bleibt die Sicherung
   auf dem Stick trotzdem sinnvoll: Poolrechner werden
   auch ohne Ankündigung neu aufgesetzt, und am nächsten
   Tag sitzen Sie vielleicht an einem anderen Platz.
2. **Sichern Sie auf einen USB-Stick**, nicht ins Profil
   und nicht auf das Netzlaufwerk der Hochschule. Ihr
   persönliches Laufwerk dort ist in vielen Pools auf
   wenige Gigabyte begrenzt; eine Sicherung hat schnell
   2 bis 3 GB und mehr, mit Kursen und PlatformIO
   deutlich darüber. Reicht der
   Platz nicht, bricht das Schreiben nach einigen Minuten
   ab, und Sie stehen ohne Sicherung da. Auf dem Stick
   bleibt außerdem das Profil klein, und Ihre Logins
   liegen nicht auf einem Server der Hochschule. Der
   Stick muss **exFAT** oder **NTFS** formatiert sein
   (FAT32 nimmt keine Dateien über 4 GB) und genug
   freien Platz haben; ein FAT32-Laufwerk erkennt das
   Skript, bevor es schreibt. So geht es: Menüpunkt
   **[3]** wählen und bei „Wohin soll die Sicherung?“
   die Nummer des Sticks eingeben (Abschnitt 5). Die
   Sicherung liegt danach auf dem Stick im Ordner
   `clawbook`, zum Beispiel
   `E:\clawbook\home-2026-10-12-143012.tar`.

   Ohne Menü geht dasselbe mit einem Befehl:

   ```powershell
   powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\clawbook\clawbook.ps1" -Action export -File "E:\clawbook\home-2026-10-12.tar"
   ```

   `E:` durch den Laufwerksbuchstaben Ihres Sticks
   ersetzen; den Ordner legt das Skript an. Der Dateiname
   soll mit `home-` beginnen und auf `.tar` enden, dann
   findet ihn der Import später in einer Liste. Der
   Befehl startet die gespeicherte Fassung des Skripts
   ohne Menü (mehr dazu in Abschnitt 11) und tut sonst
   dasselbe wie Menüpunkt [3]. Geben Sie statt einer
   Datei einen Ordner an (`-File "E:\clawbook\"`), wählt
   das Skript den Dateinamen selbst.

   Planen Sie dafür am Ende der Sitzung einige Minuten
   ein: Das Skript hält den Container an und schreibt
   mehrere Gigabyte. Warten Sie die Meldung „Sicherung
   geschrieben: …“ ab und werfen Sie den Stick aus,
   bevor Sie ihn abziehen.
3. **Löschen Sie alte Sicherungen** im Profil regelmäßig
   (Abschnitt 5) und bewahren Sie den Stick sicher auf —
   er enthält Ihre Logins.
4. **Fehlen die VSCodePacks** nach einem Zurücksetzen
   des Rechners, richtet [10] mit [1] sie wieder ein
   (Download einmal etwa 150 MB, entpackt etwa 1 GB je
   VSCodePack).
5. **Bildschirm (Remotedesktop)** nur auf Rechnern nutzen,
   an denen nicht gleichzeitig andere angemeldet sind
   (siehe [Installation](installation.md), Abschnitt 6).

Wenn Sie nicht wissen, wie Ihr Poolrechner eingestellt
ist: Betreuung Ihrer Lehrveranstaltung fragen.

## 10. Status, SSH und Protokolle

**[6] Status anzeigen** zeigt eine Liste und danach
wieder das Menü. Die Zeilen bedeuten:

| Zeile | Bedeutung |
|---|---|
| „Buch:“ | nur bei mehreren Büchern (Abschnitt 11): Name des aktiven Buchs, sein Container, sein SSH-Host und sein Ordner |
| „Home-Volume:“ | „vorhanden“ oder „noch nicht angelegt“ |
| „Container:“ | „läuft“, „angehalten“ oder „noch nicht angelegt“ |
| „SSH-Port:“ | „offen (2222)“ oder „zu (2222)“; in weiteren Büchern steht dort deren Port |
| „Gewünschtes Image:“ | das Image, das das Skript benutzen soll, normalerweise `…:latest` |
| „Benutztes Image:“ | das Image, mit dem der Container tatsächlich läuft |
| „Schnittstelle:“ | Version der Verbindung zwischen Skript und Container (nur bei laufendem Container) |
| „Build:“ | Kennung und Datum des Images; daran erkennt die Betreuung die Image-Version (nur bei laufendem Container) |
| „Home belegt:“ | wie viel von Ihrem Home-Volume belegt ist, zum Beispiel „3,2 von 91,6 GB“ (nur bei laufendem Container); etwa so groß wird eine Sicherung |
| „Sicherungen:“ | Anzahl und Größe Ihrer Sicherungen |
| „VSCodePacks:“ | je VSCodePack eine Zeile mit Kennung, Titel und VS-Code-Version, zum Beispiel `clawbook  clawbook (ohne Kurs) (VS Code …)`; „keine (Menüpunkt [10])“, wenn noch keines eingerichtet ist |
| „Neuestes VS Code:“ | neueste Version bei Microsoft, mit „– aktualisieren mit Menüpunkt [10]“, wenn eines Ihrer VSCodePacks älter ist |

Steht bei „Schnittstelle:“ „keine (älteres Image –
aktualisieren mit Menüpunkt [2])“, ist das Image älter als
das Skript. Das Skript arbeitet trotzdem; aktualisieren
Sie bei Gelegenheit mit [2] (Abschnitt 3). Dasselbe sagt
die Meldung „Hinweis: Das Image im Container ist älter als
dieses Skript. Aktualisieren Sie es mit Menüpunkt [2].“

Die Zeile „Neuestes VS Code:“ fehlt, wenn Microsoft nicht
schnell genug antwortet; das ist kein Fehler.

**Status im Container.** Was im Container selbst los
ist, zeigt dort `clawbook status` (oder Punkt 1 im
clawbook-Menü nach `ssh clawbook`). Für Kurse und
Technikpakete sind zwei Zeilen wichtig:

| Zeile | Bedeutung |
|---|---|
| „Paket-Cache:“ | wie viel Platz die aufbewahrten Pakete im Home belegen und wo (`/home/student/.clawbook/apt/archives`), dazu die Größe der Paketlisten |
| „Wiederherstellung:“ | „nicht nötig“, „läuft“, „fertig“ oder „FEHLER“, jeweils mit den Paketnamen; bei „läuft“ der Pfad des Protokolls („Fortschritt: …“), bei „FEHLER“ der Grund und „erneut versuchen: clawbook wiederherstellen“ |

Was bei „FEHLER“ zu tun ist, steht in
[Kurse und Technikpakete](kurse-und-pakete.md), „Wenn
etwas nicht geht“.

Die Zeile „Image-Version:“ nennt die Marke des Images,
zum Beispiel `0.11.0` (bei einem selbst gebauten Image
`local`). Bei „Dienst smbd:“ steht unter Windows
„abgeschaltet“: Die Dateifreigabe (Samba) gibt es auf
diesem Weg nicht.

Das Protokoll des Containers (`wslc logs clawbook`) zeigt
beim Start einen Kasten mit den Verbindungsdaten. Ihr
privater SSH-Schlüssel steht dort nicht; das Skript holt
ihn selbst aus dem Container (Menüpunkt [5]). Container,
die mit einer älteren Fassung des Skripts angelegt
wurden, schreiben ihn noch in dieses Protokoll, bis sie
mit Menüpunkt [2] neu angelegt sind — geben Sie das
Protokoll solcher Container nicht weiter.

**[5] SSH für VS Code neu einrichten** holt den Schlüssel
frisch aus dem Container und schreibt
`%USERPROFILE%\.ssh\clawbook` und den Eintrag in
`%USERPROFILE%\.ssh\config` neu. Nützlich, wenn Sie an
diesen Dateien etwas verändert haben oder `ssh clawbook`
plötzlich nach einem Passwort fragt. Läuft der Container
nicht, sagt das Skript „Der Container läuft nicht – ich
starte ihn zuerst.“ und startet ihn.

**Protokolle:** Jeder Lauf des Skripts schreibt in
`%LOCALAPPDATA%\clawbook\logs\clawbook-JJJJMMTT-HHMMSS.log`
(eine Datei pro Lauf, die neuesten 30 bleiben); den Pfad
nennt es am Anfang und bei jedem Fehler. Scheitert der
Download des Images, steht die Meldung von `wslc` (aus dem
letzten Versuch) im Protokoll. Ihren privaten Schlüssel
schwärzt es darin. Sie dürfen das Protokoll an die
Betreuung schicken — werfen Sie vorher kurz einen Blick
hinein.

## 11. Für Fortgeschrittene

Dieser Abschnitt ist nicht nötig, um mit clawbook zu
arbeiten.

### Ohne Menü: eine Aktion direkt ausführen

Setzen Sie vor dem gewohnten Befehl die Variable
`CLAWBOOK_ACTION`; sie gilt nur für dieses
PowerShell-Fenster:

```powershell
$env:CLAWBOOK_ACTION = 'status'
irm https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/main/get-clawbook.ps1 | iex
```

Mögliche Werte: `start`, `update`, `export` (Sicherung
schreiben), `import`, `ssh`, `status`, `stop`, `reset`,
`vscode` (wie Menüpunkt [9]), `vscode-install` (wie
Menüpunkt [10], Punkt [1]) und `pakete` (wie Menüpunkt
[11]). `import` und `reset` fragen auch so nach, bevor
sie etwas ersetzen. Entfernen Sie die Variable wieder mit
`Remove-Item Env:CLAWBOOK_ACTION`, sonst führt jeder
weitere Aufruf in diesem Fenster dieselbe Aktion aus.

Bei `vscode` und `vscode-install` wählt die Variable
`CLAWBOOK_KURS` ein bestimmtes VSCodePack, zum Beispiel
`$env:CLAWBOOK_KURS = 'kurs-inf'` (`clawbook` ist das
Grundpack). Ohne sie fragt `vscode` bei mehreren
VSCodePacks nach, und `vscode-install` richtet alle
passend zum Container ein. Auch sie gilt, bis Sie sie mit
`Remove-Item Env:CLAWBOOK_KURS` entfernen.

Um bei `export` oder `import` eine Datei anzugeben
(`-File`), starten Sie die gespeicherte Fassung des
Skripts direkt (`-ExecutionPolicy Bypass` ist nötig, weil
Windows heruntergeladene Skripte sonst nicht ausführt):

```powershell
powershell -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\clawbook\clawbook.ps1" -Action import -File "E:\clawbook\home-2026-10-12.tar"
```

Beachten Sie: So läuft die **gespeicherte** Fassung. Der
Befehl von der Startseite holt vorher immer die neueste.

### Mehrere clawbooks: Bücher

Ein **Buch** ist ein eigenständiges clawbook: eigener
Container, eigenes Home, eigener Austauschordner, eigene
Sicherungen. Mehrere Bücher auf einem Rechner trennen
zum Beispiel zwei Lehrveranstaltungen oder geben einem
Experiment einen Ort, den Sie danach wegwerfen. Wer nur
ein clawbook braucht, merkt von Büchern nichts.

Ihr clawbook ist das Buch **standard**. Jedes Buch hat
einen Ordner:

```text
%USERPROFILE%\clawbook\<name>\
    austausch\      im Container ~/austausch
    sicherungen\    die Sicherungen dieses Buchs
    buch.json       Steckbrief: Container, Volume, Ports, SSH-Host
```

| | Buch `standard` | Buch `<name>` |
|---|---|---|
| Container | `clawbook` | `clawbook-<name>` |
| Home-Volume | `clawbook-home` | `clawbook-home-<name>` |
| SSH | `ssh clawbook` (Port 2222) | `ssh clawbook-<name>` (nächster freier Port ab 2223) |
| Remotedesktop | Port 3390 | nächster freier Port ab 3391 |
| Sicherung | `home-<datum>.tar` | `home-<name>-<datum>.tar` |

**Umzug beim ersten Start.** Vor den Büchern lagen
`austausch` und `sicherungen` direkt in
`%USERPROFILE%\clawbook\`. Das Skript fragt einmal
„Jetzt umziehen? [J/n]“ und verschiebt beide nach
`standard\`. Weil der Austauschordner in den Container
eingebunden ist, legt es den Container danach einmal neu
an; Ihr Home bleibt, laufende Programme im Container
enden. Lässt sich ein Ordner nicht verschieben (eine
Datei darin ist geöffnet), bleibt er, wo er ist, das
Skript arbeitet damit weiter und fragt beim nächsten
Start wieder. Mit `n` bleibt alles am alten Ort. Im
Testmodus (Skript aus einem anderen Stand) ist `n` die
Vorgabe, weil eine ältere normale Fassung die Ordner am
neuen Ort nicht findet.

**[13] Buch wechseln oder neues Buch anlegen** zeigt die
Bücher und „neues Buch anlegen“. Ein Name besteht aus
Kleinbuchstaben, Ziffern und Bindestrichen (höchstens
24 Zeichen). Das neue Buch ist zunächst leer: Das Menü
bietet „neu einrichten“ oder „aus einer Sicherung
importieren“ an — dort erscheinen auch die Sicherungen
des Buchs `standard`, so zieht ein Home von Buch zu
Buch.

Sobald es zwei Bücher gibt, fragt das Skript beim Start
„Welches Buch möchten Sie öffnen?“ (Enter nimmt das
zuletzt benutzte) und nennt das aktive Buch in der
Kopfzeile des Menüs. Mehrere Bücher dürfen gleichzeitig
laufen. Die VSCodePacks gelten für alle Bücher; [9]
verbindet VS Code mit dem aktiven Buch. Ein Eintrag im
Startmenü fragt bei mehreren Büchern ebenfalls nach dem
Buch.

**[14] dieses Buch wegwerfen** erscheint nur in anderen
Büchern als `standard`. Es löscht Container, Home,
SSH-Eintrag und den Ordner des Buchs samt Austauschordner
und Sicherungen. Vorher verlangt es den Namen des Buchs
als Bestätigung und bietet eine Sicherung an; sie kommt
in den Ordner `sicherungen` des Buchs `standard`. Das
Buch `standard` lässt sich nicht wegwerfen, nur
zurücksetzen (Abschnitt 8).

Ohne Frage wählt die Variable `CLAWBOOK_BUCH` ein Buch,
zum Beispiel `$env:CLAWBOOK_BUCH = 'standard'` vor dem
gewohnten Befehl (beim direkten Start des Skripts:
`-Buch standard`).

### Rechnername des Containers

Das Skript gibt dem Container seinen Namen auch als
Rechnernamen: Die Eingabezeile im Container zeigt
`student@clawbook:~$`, in einem weiteren Buch
`student@clawbook-<name>:~$`. So sehen Sie in jedem
Terminal, in welchem clawbook Sie gerade arbeiten. Der
Name wird beim Anlegen des Containers gesetzt; ein
Container aus einer älteren Fassung bekommt ihn mit der
nächsten Aktualisierung über [2].

Lehnt die WSL-Version des Rechners die Option dafür ab
(`wslc run --hostname`), legt das Skript den Container
von selbst ohne festen Rechnernamen an; die Eingabezeile
zeigt dann eine zufällige Kennung, sonst ändert sich
nichts. Mit `$env:CLAWBOOK_HOSTNAME = '0'` vor dem
gewohnten Befehl verzichtet das Skript von vornherein
darauf. Das brauchen Sie nur, wenn das Anlegen des
Containers trotz des zweiten Versuchs an dieser Option
scheitert.

### Eine andere Image-Version benutzen (Testmodus)

Macht ein neues Image Probleme, oder sollen Sie einen
Testkandidaten ausprobieren, können Sie für einen Aufruf
eine bestimmte Version wählen. Die Kennung (`<tag>`)
bekommen Sie von der Betreuung:

```powershell
$env:CLAWBOOK_IMAGE = 'ghcr.io/schlingensiepen/clawbook-lehre:<tag>'
irm https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/main/get-clawbook.ps1 | iex
```

Im Menü heißt Punkt [2] dann nicht mehr „auf das neueste
Image aktualisieren“, sondern **„[2] auf das Image <tag>
wechseln (Testmodus)“**. Hat der Container noch ein
anderes Image, ist dieser Punkt die Vorgabe: Über dem
Menü steht „Der Container läuft noch mit `<alt>`; mit
Enter wechseln Sie auf `<tag>`.“, und Enter wechselt. Das Skript
legt den Container mit dieser Version an, Ihr Home
bleibt. Läuft schon die gewünschte Version, bleibt [1]
die Vorgabe. „[6] Status anzeigen“ zeigt die Version
unter „Gewünschtes Image“ und „Benutztes Image“.

Die Einstellung gilt nur für dieses PowerShell-Fenster
(oder bis `Remove-Item Env:CLAWBOOK_IMAGE`). Der nächste
normale Aufruf nimmt wieder `:latest`; der Container läuft
aber mit der gewählten Version weiter, bis Sie im
normalen Menü **[2] auf das neueste Image aktualisieren**
wählen.

### Skript aus einem anderen Stand laden

`CLAWBOOK_REF` bestimmt, aus welchem Branch oder Tag des
Repositorys das Verwaltungs-Skript und die
Kursbeschreibungen für das VSCodePack geladen werden
(Vorgabe `main`). Das brauchen Sie nur, wenn die
Betreuung Sie bittet, einen Teststand auszuprobieren.
Laden Sie dann auch den Einstiegsbefehl aus demselben
Stand:

```powershell
$env:CLAWBOOK_REF = '<ref>'
irm https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/<ref>/get-clawbook.ps1 | iex
```

Das Skript meldet dann „clawbook: Testmodus, lade aus
<ref>“. Ihre normale Installation bleibt dabei, wie sie
ist: Die Testfassung liegt in einer eigenen Datei
(`%LOCALAPPDATA%\clawbook\clawbook-test.ps1`), und die
Einträge „clawbook VS Code …“ im Startmenü legt sie weder
an, noch ändert sie sie — sie starten weiter die normale
Fassung. Einzige Ausnahme: Entfernen Sie im Testmodus ein
VSCodePack, verschwindet auch dessen Eintrag, weil er
sonst auf ein gelöschtes Pack zeigte. VS Code starten Sie
im Testmodus über Menüpunkt [9]. Zurück zum Normalfall: `Remove-Item
Env:CLAWBOOK_REF` oder ein neues PowerShell-Fenster.
`CLAWBOOK_REF` und `CLAWBOOK_IMAGE` lassen sich
kombinieren.

### Dateien im Windows-Explorer mit Mutagen

Für den Alltag reicht VS Code. Wenn Sie Ihre
Projektdateien aber zusätzlich unter Windows haben wollen —
für ein Programm, das nicht in den Container schauen kann,
etwa Office oder den Explorer —, können Sie **Mutagen**
benutzen. Mutagen hält einen Windows-Ordner und einen
Ordner im Container in **beide Richtungen** synchron, über
die SSH-Verbindung `clawbook`. Es ist eine einzelne `.exe`
ohne Installation und braucht keine Administrator-Rechte.

1. Von der Mutagen-Website (<https://mutagen.io>, Bereich
   Downloads) das Windows-Paket laden und die `mutagen.exe`
   in einen Ordner entpacken, zum Beispiel
   `%USERPROFILE%\clawbook\mutagen\`.
2. In PowerShell eine Synchronisation anlegen. Ordner wie
   `node_modules` und `.venv` nehmen Sie aus: Sie sind
   riesig, Windows kann mit ihrem Inhalt nichts anfangen,
   und sie werden im Container neu erzeugt.

   ```powershell
   cd $env:USERPROFILE\clawbook\mutagen
   .\mutagen.exe sync create --name clawbook-source `
     --ignore node_modules --ignore .venv --ignore __pycache__ `
     clawbook:/home/student/source $env:USERPROFILE\clawbook\source
   ```

3. Prüfen mit `.\mutagen.exe sync list`; beenden mit
   `.\mutagen.exe sync terminate clawbook-source`. Nach
   einem Neustart von Windows starten Sie Mutagen mit
   `.\mutagen.exe daemon start` wieder.

Die Kopie unter Windows ist eine **Kopie** — die Wahrheit
liegt im Container. Ändern Sie eine Datei nur auf **einer**
Seite. Wird dieselbe Datei auf beiden Seiten geändert,
meldet Mutagen einen Konflikt (sichtbar in
`.\mutagen.exe sync list`) und überschreibt keine der beiden
Fassungen, bis Sie ihn auflösen. Nach einem Import oder
Zurücksetzen die Synchronisation beenden und neu anlegen.

## Wenn etwas nicht geht

- **`ssh clawbook`: „Connection refused“** — der Container
  läuft nicht (zum Beispiel nach einem Neustart von
  Windows). Den Befehl ausführen, Enter.
- **Menü zeigt „(Container: noch nicht angelegt)“, obwohl
  Sie gestern gearbeitet haben** — normal nach einem
  Zurücksetzen oder Import; das Volume mit Ihren Daten ist
  da. „starten und verbinden“ legt den Container neu an.
- **„Zu wenig Platz in …“** beim Sichern — Platz schaffen
  (alte Sicherungen löschen) oder direkt auf einen
  USB-Stick sichern (Abschnitt 9). Der Container läuft
  danach wieder.
- **„Hinweis: Der Stand (~/.clawbook/stand.json) ließ sich
  nicht speichern. Es geht trotzdem weiter.“** — kein
  Grund zur Sorge: Die Sicherung oder Aktualisierung läuft
  normal weiter; nur die Angaben unter „Stand der
  Sicherung“ fehlen später.
- **„Keine gültige Sicherung gewählt.“** — beim Import eine
  Nummer aus der Liste oder einen vollständigen Pfad
  eingeben; die Datei muss existieren.
- **Import fehlgeschlagen** — Abschnitt 7: mit [4] die
  automatische Sicherung zurückholen, die das Skript
  genannt hat.
- **„Hinweis: Im importierten Home fehlt ~/source oder der
  Schlüssel.“** — die Sicherung ist unvollständig oder
  stammt nicht von clawbook. Der Container läuft trotzdem;
  prüfen Sie mit `ssh clawbook`, was da ist. Ihr
  vorheriger Stand liegt als automatische Sicherung im
  Sicherungsordner.
- **Nach dem Aktualisieren fehlt ein Werkzeug** —
  `clawbook check` (oder Menüpunkt 2 im clawbook-Menü)
  im Container zeigt es; melden Sie es bei der Betreuung
  Ihrer Lehrveranstaltung. Bis es ein korrigiertes Image
  gibt, hilft eine ältere Version (Abschnitt 11). Eigene
  Installationen außerhalb des Homes sind nach einer
  Aktualisierung weg (Abschnitt 3). Fehlt ein Werkzeug
  eines Kurses, läuft vielleicht noch die
  Wiederherstellung: `clawbook status`, Zeile
  „Wiederherstellung:“ (Abschnitt 10).
- **„Hinweis: Die Wiederherstellung der Kurse und
  Technikpakete im Container ist fehlgeschlagen. Prüfen
  Sie sie mit Menüpunkt [11].“** — siehe
  [Kurse und Technikpakete](kurse-und-pakete.md), „Wenn
  etwas nicht geht“.
- **Die Sicherung ist viel größer als erwartet** — Kurse
  und eine vorgeladene PlatformIO-Plattform liegen mit im
  Home (Abschnitt 5).
- **„Der Container braucht länger als sonst …“** — eine
  Minute warten, Befehl erneut, Enter. Mehr dazu in der
  [Installation](installation.md), „Wenn etwas nicht
  geht“.
- **Probleme mit VS Code oder dem VSCodePack** — siehe
  [Installation](installation.md), „VS Code und
  VSCodePack“.
- **Protokoll gesucht** — `%LOCALAPPDATA%\clawbook\logs\`;
  das Skript nennt den Pfad am Anfang jedes Laufs.
