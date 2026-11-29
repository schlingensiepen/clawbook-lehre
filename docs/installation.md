# Installation: clawbook starten und verbinden

Stand: 2026-11-29

Diese Anleitung bringt clawbook auf Ihren Windows-Rechner:
Sie führen einen Befehl aus, warten, bis der Arbeitsrechner
läuft, und verbinden sich dann mit Terminal, VS Code und
Bildschirm. Administrator-Rechte brauchen Sie dafür nicht.
Planen Sie für den ersten Durchlauf etwa eine Stunde ein;
das meiste davon ist Wartezeit beim Herunterladen.

Wenn Sie noch nicht wissen, was clawbook ist, oder ein Wort
nicht kennen (Container, Image, Volume, SSH, Port …): Der
[Wegweiser](README.md) erklärt das Projekt und die
Begriffe.

Schreibweise in dieser Anleitung: Pfade wie
`%USERPROFILE%\clawbook` sind Windows-Pfade;
`%USERPROFILE%` steht für Ihr Benutzerprofil, meist
`C:\Users\<ihr-name>`. So können Sie sie in die Adresszeile
des Windows-Explorers einfügen. In PowerShell heißt
dasselbe `$env:USERPROFILE`. Meldungen des
Verwaltungs-Skripts stehen hier wörtlich in
Anführungszeichen.

## 1. Voraussetzungen

> **Studieren Sie an der TH Ingolstadt?** In den CIP-Pools
> sind WSL und WSLC bereits installiert. Wollen Sie
> clawbook woanders nutzen, folgen Sie den Hinweisen zur
> [Installation zu Hause](#wsl-zu-hause-installieren).

> **Arbeiten Sie an einem Poolrechner?** In vielen Pools
> wird Ihr Windows-Profil beim Abmelden gelöscht — und
> mit ihm alles, was clawbook dort ablegt: Ihr
> Home-Verzeichnis im Container mit Projekten und
> Anmeldungen. Schreiben Sie deshalb **vor jedem
> Abmelden** eine Sicherung auf einen USB-Stick und
> importieren Sie sie beim nächsten Mal. Das
> Netzlaufwerk der Hochschule ist für die Sicherung oft
> zu klein. Wie das geht, steht in der
> [Pflege](pflege.md#9-auf-hochschul--und-poolrechnern),
> Abschnitt 9 — lesen Sie ihn, bevor Sie am ersten Tag
> gehen.

Sie brauchen:

- **Windows 11 oder Windows 10** mit **WSL ab Version
  3.0.1** (Prüfung unten). WSL, das „Windows-Subsystem
  für Linux", ist ein Bestandteil von Windows, der
  Linux-Programme ausführt. WSLC ist der Teil davon, der
  Container verwaltet; er bringt den Befehl `wslc` mit,
  den das Skript nutzt. Beide haben dieselbe
  Versionsnummer.
- Den **OpenSSH-Client** von Windows (Prüfung unten).
- **Platz auf der Festplatte**: Das Image ist mehrere
  Gigabyte groß, und Ihr Home-Verzeichnis im Container
  wächst mit Ihren Projekten. Rechnen Sie mit mindestens
  20 GB freiem Platz; das VS Code aus Abschnitt 5 braucht
  noch einmal etwa 1 GB (Download etwa 150 MB, entpackt
  etwa 1 GB).
- **Internetzugang** zu GitHub, zu `ghcr.io` (dort liegt
  das Image) und zu Microsoft (dort holt das Skript
  VS Code). Für den ersten Start werden einige GB
  geladen: Nehmen Sie eine stabile Verbindung
  (Hochschule, zu Hause), nicht das WLAN im Zug oder
  einen Handy-Hotspot.

### WSL prüfen

Windows PowerShell öffnen: Startmenü, „PowerShell"
eintippen, Enter. Es öffnet sich ein Fenster (meist mit
blauem Hintergrund), in dem jede Zeile mit `PS C:\…>`
beginnt — das ist das Terminal von Windows. Dort
eingeben:

```powershell
wsl --version
```

Die erste Zeile zeigt die WSL-Version. Das Skript prüft
später dieselbe Versionsreihe über den Befehl `wslc` und
meldet, wenn sie nicht reicht: „Ihre WSL-Version ist zu
alt: wslc 3.x.y, nötig ist mindestens 3.0.1." Ist die
Version älter als 3.0.1, aktualisieren Sie WSL mit:

```powershell
wsl --update
```

Das geht **ohne** Administrator-Rechte. Das Skript aus dem
nächsten Schritt bietet Ihnen das auch selbst an, wenn
die Version zu alt ist; folgen Sie dann seinen Hinweisen.

Zeigt `wsl --version` einen Fehler oder ist der Befehl
unbekannt, ist WSL auf dem Rechner noch gar nicht
installiert. Auf einem Hochschul-Rechner wenden Sie sich
dann an die IT oder an die Betreuung Ihrer
Lehrveranstaltung; auf Ihrem eigenen Rechner hilft der
nächste Abschnitt.

### WSL zu Hause installieren

Auf Ihrem eigenen Windows-Rechner richten Sie WSL und
WSLC einmalig selbst ein. Nur der erste Schritt braucht
Administrator-Rechte.

1. PowerShell **als Administrator** öffnen: Startmenü,
   „PowerShell" eintippen, Rechtsklick → „Als
   Administrator ausführen". Dann:

   ```powershell
   wsl --install --no-distribution
   ```

   Das installiert WSL ohne eine eigene
   Linux-Distribution (die brauchen Sie für clawbook
   nicht). Das Skript empfiehlt an dieser Stelle das
   kürzere `wsl --install` — das geht genauso, installiert
   aber zusätzlich Ubuntu, das nur Platz kostet. Danach
   **Windows neu starten**.
2. Eine normale PowerShell öffnen (ohne Administrator)
   und WSL auf den neuesten Stand bringen — damit kommt
   auch WSLC (der Befehl `wslc`):

   ```powershell
   wsl --update
   ```

3. Prüfen:

   ```powershell
   wsl --version
   wslc version
   ```

   Beide müssen mindestens **3.0.1** zeigen. Meldet
   PowerShell, `wslc` sei nicht erkannt, obwohl das Update
   durchgelaufen ist: Das Fenster schließen, ein neues
   PowerShell-Fenster öffnen und noch einmal prüfen — ein
   offenes Fenster kennt neu hinzugekommene Befehle noch
   nicht.

**WSL war schon installiert und wurde nur
aktualisiert:** War WSL auf Ihrem eigenen Rechner schon
von früher vorhanden und haben Sie es nur mit
`wsl --update` auf den neuen Stand gebracht, kann ein
Windows-Feature fehlen, das clawbook braucht:
`VirtualMachinePlatform` (in der Liste der
Windows-Features „VM-Plattform"). `wsl --update` schaltet
keine Windows-Features ein. Der erste Start bricht dann
mit der Meldung `HCS_E_SERVICE_NOT_AVAILABLE` ab.
Schalten Sie das Feature in einer PowerShell **als
Administrator** ein:

```powershell
dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart
```

Danach **Windows neu starten** und den Befehl aus
Abschnitt 2 erneut ausführen. Meldet `dism`, dass das
Feature schon eingeschaltet ist, prüfen Sie, ob die
Virtualisierung im BIOS/UEFI eingeschaltet ist (siehe
unten). Nach einer frischen
Installation mit `wsl --install` (Schritt 1) ist das
Feature bereits eingeschaltet.

Klappt Schritt 1 nicht, weil die Virtualisierung
ausgeschaltet ist (Meldung mit „Virtual Machine Platform"
oder „Virtualisierung"), muss sie im BIOS/UEFI des
Rechners eingeschaltet werden; die Microsoft-Anleitung
dazu: <https://learn.microsoft.com/windows/wsl/install>.

### OpenSSH-Client prüfen

```powershell
ssh -V
```

Erscheint eine Versionsnummer (`OpenSSH_…`), ist alles da.
Kommt „nicht erkannt", fehlt der OpenSSH-Client: Unter
„Einstellungen → System → Optionale Features" (bei
Windows 10: „Apps → Optionale Features") nach „OpenSSH"
suchen und den **OpenSSH-Client** hinzufügen. Das geht
meist ohne Administrator-Rechte; wenn nicht, IT fragen.

### Wenn die Hochschule etwas blockiert

Auf Hochschul-Rechnern kann einiges gesperrt sein: der
Zugriff auf GitHub, `ghcr.io` oder die Download-Server
von Microsoft (Proxy, Firewall), das Ausführen von
PowerShell-Skripten, oder der Virenschutz meldet den
Befehl aus Abschnitt 2. Das können Sie nicht selbst
lösen. Notieren Sie die Meldung (Foto oder kopierter
Text) und wenden Sie sich an die Betreuung Ihrer
Lehrveranstaltung; sie klärt es mit der IT.

## 2. Der eine Befehl

Alles Weitere erledigt ein Verwaltungs-Skript. Sie müssen
es nicht herunterladen oder installieren: Ein Befehl holt
immer die aktuelle Fassung und startet sie. Derselbe
Befehl dient später auch zum Starten, Aktualisieren und
Sichern.

1. Windows PowerShell öffnen (kein Administrator nötig;
   Fenster mit `PS C:\…>`, siehe Abschnitt 1).
2. Diesen Befehl kopieren, in PowerShell mit **Rechtsklick**
   (oder `Strg+V`) einfügen und mit Enter ausführen:

   ```powershell
   irm https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/main/get-clawbook.ps1 | iex
   ```

   `irm` lädt das Skript aus dem Internet, `iex` führt es
   aus. Das Skript landet unter
   `%LOCALAPPDATA%\clawbook\clawbook.ps1`; dort können Sie
   es jederzeit nachlesen. Als Erstes nennt es den Pfad
   seines Protokolls („Protokoll: …") — den brauchen Sie
   nur, wenn etwas schiefgeht.

3. Das Skript prüft WSL und den OpenSSH-Client und sagt
   Ihnen, wenn etwas fehlt (dann zurück zu Abschnitt 1).
   Ist WSL zu alt, bietet es `wsl --update` an: Mit
   Enter bestätigen, das Skript macht danach von selbst
   weiter. Öffnet es dafür ein neues PowerShell-Fenster,
   machen Sie dort weiter und schließen das alte.
4. Es erscheint ein Menü. Beim allerersten Mal sieht es
   so aus:

   ```text
   clawbook – was möchten Sie tun?
     [1] neu einrichten (Vorgabe)
     [2] aus einer Sicherung importieren
     [0] beenden
   Auswahl [1]
   ```

   Enter drücken (oder `1` eingeben) wählt **neu
   einrichten**. Punkt 2 brauchen Sie nur, wenn Sie schon
   eine Sicherung von einem anderen Rechner mitbringen —
   das steht in der [Pflege-Anleitung](pflege.md),
   Abschnitt 6.

**Das Skript endet nach jeder Menüwahl.** Wenn Sie es
erneut brauchen — gleich für VS Code in Abschnitt 5 und
später für jeden Start —, führen Sie denselben Befehl
noch einmal aus: im selben PowerShell-Fenster die
**Pfeiltaste nach oben** drücken (holt den letzten Befehl
zurück) und Enter, oder den Befehl erneut einfügen. Sobald
VS Code eingerichtet ist, gibt es außerdem den Eintrag
„clawbook VS Code" im Startmenü, der Container und VS Code
in einem Zug startet (Abschnitt 5).

Erscheint stattdessen eine **rote Fehlermeldung**: nicht
schließen — das Skript wartet mit „Zum Beenden Enter
drücken", damit Sie den Text lesen können. Schauen Sie in
den Abschnitt „Wenn etwas nicht geht" am Ende dieser
Seite.

## 3. Was beim ersten Start passiert

**Jetzt müssen Sie nichts tun, nur warten.** Das Skript
sagt Ihnen, was es gerade tut:

- **Image laden** — das Image ist die fertige Vorlage des
  Arbeitsrechners mit allen Werkzeugen. Es ist **mehrere
  Gigabyte** groß. Das Skript zeigt den Fortschritt des
  Downloads und sagt dazu: „Das kann 5 bis 20 Minuten
  dauern – bitte nicht abbrechen und das Fenster offen
  lassen." Genau das: nicht `Strg+C` drücken, das Fenster
  nicht schließen, WLAN oder Netzkabel nicht trennen. Der
  Download passiert nur beim ersten Mal und bei einer
  Aktualisierung. Ein kleines Hilfsimage für spätere
  Sicherungen wird gleich mitgeladen.
- **Home-Volume anlegen** — ein Volume ist ein eigener
  Speicherbereich für Ihre Daten, getrennt vom Image.
  Darin liegt Ihr Home-Verzeichnis `/home/student` mit
  allem, was Sie später einrichten. Es überlebt
  Aktualisierungen des Images.
- **Container anlegen und starten** — der Container ist
  das laufende Exemplar des Images.
- **Warten auf den Container** — der erste Start
  („Kaltstart") dauert **bis zu drei Minuten**, weil der
  Container seine Schlüssel erzeugt. Das Skript wartet und
  meldet sich dann.
- **SSH einrichten** — damit Sie sich verbinden können
  (Erklärung im nächsten Abschnitt).

Am Ende zeigt das Skript einen grünen Kasten „clawbook
läuft. So geht es weiter:" mit drei nummerierten
Schritten: Terminal (`ssh clawbook` in einem neuen
PowerShell-Fenster), VS Code und Remotedesktop
(`mstsc /v:localhost:3390`). Beim Punkt VS Code steht,
dass das Skript jetzt endet: Um VS Code einzurichten oder
zu starten, starten Sie das Skript noch einmal — mit
demselben Befehl wie eben (im selben Fenster: Pfeiltaste
nach oben, Enter) — und wählen Menüpunkt [9]. Danach geht
es auch über den Eintrag „clawbook VS Code" im Startmenü.
Diesen Kasten sehen Sie bei jedem Start wieder; die
Abschnitte 4 bis 6 erklären die drei Schritte
ausführlich.

### Das Menü ab dem zweiten Aufruf

Die Menüpunkte [3] bis [12] gibt es erst, wenn der erste
Start aus diesem Abschnitt einmal durchgelaufen ist (das
Home-Volume also vorhanden ist). Ab dann zeigt der Befehl
aus Abschnitt 2 das vollständige Menü:

```text
clawbook – was möchten Sie tun?
  (Container: läuft)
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

Für die Installation brauchen Sie daraus nur Punkt [9]
(Abschnitt 5). Punkt [11] fügt Werkzeuge für eine
Lehrveranstaltung hinzu; das erklärt
[Kurse und Technikpakete](kurse-und-pakete.md). Punkt
[12] öffnet die tmux-Sitzungen des Containers als Tabs
(Abschnitt 4). Punkt [13] ist für mehrere clawbooks auf
einem Rechner gedacht ([Pflege](pflege.md), Abschnitt 11).
Alles andere steht in der
[Pflege-Anleitung](pflege.md).

### Was das Skript auf Ihrem Rechner eingerichtet hat

- **Einen SSH-Schlüssel** unter `%USERPROFILE%\.ssh\clawbook`.
  SSH ist das Verfahren, mit dem Sie sich von Windows aus
  im Container anmelden. Statt eines Passworts dient eine
  Schlüsseldatei; sie ist nur für Ihren Windows-Benutzer
  lesbar. Behandeln Sie sie wie ein Passwort: nicht
  kopieren, nicht verschicken.
- **Den Host `clawbook`** in der Datei
  `%USERPROFILE%\.ssh\config`. Damit weiß SSH, dass
  `clawbook` den Container auf Ihrem eigenen Rechner
  (Adresse `127.0.0.1`, Port 2222) meint und welchen
  Schlüssel es nehmen soll. Der Eintrag steht zwischen
  zwei Markierungszeilen; das Skript pflegt ihn selbst,
  ändern Sie ihn nicht von Hand.
- **Den Austauschordner**
  `%USERPROFILE%\clawbook\standard\austausch`.
  Er ist im Container als `~/austausch` sichtbar — der
  einzige Ordner, den Windows und Container gemeinsam
  sehen (Abschnitt 7). `~` ist im Container die Abkürzung
  für Ihr Home-Verzeichnis `/home/student`.
- **Den Ordner für Sicherungen**
  `%USERPROFILE%\clawbook\standard\sicherungen` (siehe
  [Pflege](pflege.md)).

Das eigene VS Code (Abschnitt 5) kommt erst mit
Menüpunkt [9] dazu.

## 4. Verbinden im Terminal

Öffnen Sie ein **neues** PowerShell-Fenster (das Fenster,
in dem das Skript lief, lassen Sie am besten offen — Sie
brauchen es in Abschnitt 5 gleich wieder) und geben Sie
ein:

```powershell
ssh clawbook
```

Beim allerersten Verbinden merkt sich SSH den Container als
bekannten Rechner und zeigt „Permanently added …" — das ist
normal und kommt nicht wieder.

Sie sind jetzt im Container angemeldet, als Benutzer
`student`. Alles, was Sie hier eingeben, läuft im
Container, nicht unter Windows.

**Beim ersten Mal: GitHub-Anmeldung.** Gleich nach dem
Verbinden fragt der Container, ob Sie sich bei GitHub
anmelden wollen („GitHub-Anmeldung … Sie sind in clawbook
noch nicht bei GitHub angemeldet."), mit der Auswahl
„1 Jetzt bei GitHub anmelden (empfohlen)" und
„2 Abbrechen – weiter zum Menü". Haben Sie schon ein
GitHub-Konto, drücken Sie Enter und folgen Sie den
Schritten in [Setup: GitHub](setup/github.md) — das
dauert wenige Minuten. Haben Sie noch keins, legen Sie
es jetzt an: im Browser unter Windows, wie in
[Setup: GitHub](setup/github.md#konto-anlegen)
beschrieben, etwa fünf Minuten. Lassen Sie das
PowerShell-Fenster mit der Frage so lange offen und
drücken Sie danach Enter. Den Studierenden-Antrag
(Student Developer Pack) brauchen Sie für die Anmeldung
nicht; er kann später folgen. Die Anmeldung kommt
zuerst, weil `git` und der WorkspaceManager `wsm`
(Abschnitt 8) sie brauchen. Wählen Sie doch `2`, kommt
die Frage beim nächsten `ssh clawbook` wieder.

**Danach: das clawbook-Menü.** Es öffnet sich einmal pro
Anmeldung und sieht etwa so aus:

```text
clawbook - Menü
  GitHub: angemeldet als <ihr-name>
  1  Status
  2  Werkzeuge prüfen
  3  Schlüssel anzeigen
  4  Stand anzeigen
  5  Stand schreiben (~/.clawbook/stand.json)
  6  Pakete und Kurse
  7  GitHub-Anmeldung prüfen
  8  Menü beim Anmelden per SSH nicht mehr zeigen
  9  NotebookLM-Anmeldung prüfen und anmelden
 10  Agenten-Ausstattung (MCP-Server, Skills, Schlüssel)
  0  Beenden
Ihre Wahl:
```

Mit `0` und Enter schließen Sie das Menü und landen in
der normalen Eingabezeile: Sie wechselt von `PS C:\…>`
zu `student@…:~$`. Mit dem Befehl `clawbook` holen Sie
das Menü jederzeit zurück; darauf weist auch die Meldung
„Das clawbook-Menü öffnen Sie jederzeit wieder mit:
clawbook" hin. Was die Menüpunkte tun, steht in
Abschnitt 8.

Vor dem Menü kann noch eine Frage stehen wie „Für Craft
Anything gibt es eine neue Version. Jetzt aktualisieren?
[j/N]". Sie kommt nur, wenn Sie ein Technikpaket
installiert haben, das sich auf diesem Weg aktuell hält,
und wenn es dafür eine neuere Version gibt; mehr dazu in
[Kurse und Technikpakete](kurse-und-pakete.md#neue-versionen-beim-start),
Abschnitt 6.

Wollen Sie das Menü beim Verbinden nicht mehr sehen,
wählen Sie **8 „Menü beim Anmelden per SSH nicht mehr
zeigen"**; mit demselben Punkt (dann „… wieder zeigen")
schalten Sie es wieder ein. Im Terminal von VS Code, in
tmux-Fenstern und bei einzelnen Befehlen wie
`ssh clawbook <befehl>` öffnet sich das Menü nie.

Mit `exit` kommen Sie zurück nach PowerShell; der
Container läuft weiter.

Für die tägliche Arbeit brauchen Sie dieses Terminal nicht
unbedingt: VS Code (Abschnitt 5) bringt ein eigenes
Terminal mit, das genauso im Container läuft.

### tmux-Sitzungen als Tabs: Menüpunkt [12]

Agenten laufen im Container gern lange in tmux-Sitzungen
(`wsm` startet sie darin). **[12] tmux-helper starten**
öffnet diese Sitzungen als Tabs im Windows Terminal:
Das Skript startet den Container, falls nötig, lädt beim
ersten Mal das Programm
[tmux-helper](https://github.com/schlingensiepen/tmux-helper)
(ein eigenes Projekt, etwa 15 MB) von GitHub nach
`%LOCALAPPDATA%\clawbook\tmux-helper\`, prüft die Datei
gegen die Prüfsumme (SHA-256), die im Skript selbst für
genau diese Fassung hinterlegt ist, trägt den Host
`clawbook` in dessen Host-Liste ein und startet es in
einem eigenen Fenster. Welche Fassung von tmux-helper
gilt, legt das Skript fest; eine neuere kommt mit einer
neuen Fassung des Skripts. Ohne Internet nimmt es die
gespeicherte. In tmux-helper wählen Sie den Host
`clawbook`; Enter öffnet alle laufenden Sitzungen als
Tabs, `n` fügt einen weiteren Host hinzu.

Dafür braucht der Rechner **Windows Terminal** (`wt.exe`);
ab Windows 11 ist es dabei. Fehlt es (etwa auf
Poolrechnern mit Windows Server), sagt das Skript das und
nennt den Weg: Microsoft Store (<https://aka.ms/terminal>)
oder `winget install Microsoft.WindowsTerminal` — je nach
Rechner mit Administrator-Rechten oder über die IT Ihrer
Hochschule. Ohne Windows Terminal startet tmux-helper auf
Nachfrage trotzdem, zeigt die Sitzungen aber nur an.

## 5. Verbinden mit VS Code

Mit Visual Studio Code bearbeiten Sie Ihre Projekte im
Container so, als lägen sie unter Windows: Der Editor
läuft unter Windows, Dateien, Terminal und Git aber im
Container. Das ist schneller und zuverlässiger, als die
Dateien nach Windows zu kopieren.

Das Verwaltungs-Skript richtet dafür ein eigenes,
fertig eingestelltes VS Code ein — das **VSCodePack**. Es
liegt getrennt von allem, was sonst auf dem Rechner
installiert ist, braucht keine Administrator-Rechte, hat
die Erweiterungen **Remote - SSH** und **tmux Sessions**
(tmux-Sitzungen des Containers in VS Code öffnen) schon an
Bord, kennt `clawbook` als Linux-Rechner und sendet keine
Nutzungsdaten an Microsoft (Telemetrie aus). Im Container
richtet es beim ersten Verbinden die Python-Werkzeuge und
**Foam** (Notizen und Wissensbasis in Markdown) ein. Ein
VS Code, das Sie vielleicht schon haben, bleibt
unberührt.

Zunächst gibt es ein VSCodePack, das Grundpack
`clawbook`. Fügen Sie später einen Kurs hinzu, bekommt
jeder Kurs ein eigenes VSCodePack mit seinen
Erweiterungen; alle verbinden sich mit demselben
Container. Das erklärt
[Kurse und Technikpakete](kurse-und-pakete.md). Für die
Installation genügt das Grundpack.

Zur Lizenz: VS Code ist kostenlos, aber Microsoft gibt
es unter eigenen Bedingungen heraus. Deshalb verteilt
das Projekt VS Code nicht selbst — das Skript lädt es
bei jeder Installation direkt bei Microsoft, auf Ihren
Rechner und in Ihrem Namen. Für Sie ändert das nichts;
es erklärt nur, warum der Download etwas dauert.

VS Code gibt es auf Deutsch und auf Englisch; das
VSCodePack startet zunächst auf Englisch. Die Menüs stehen
hier deshalb in beiden Sprachen.

### VS Code starten und verbinden

Alles in einem Durchlauf: Menüpunkt [9] richtet das
VSCodePack beim ersten Mal selbst ein und startet dann
VS Code. Planen Sie dafür **etwa 5 bis 15 Minuten** ein
(Download und Einrichten im Container) und lassen Sie das
PowerShell-Fenster so lange offen.

1. Den Befehl aus Abschnitt 2 erneut ausführen
   (Pfeiltaste nach oben, Enter) und im Menü `9`
   eingeben: **[9] VS Code starten**. Läuft der
   Container nicht, startet das Skript ihn zuerst („Der
   Container läuft nicht – ich starte ihn zuerst.").
2. Beim ersten Mal meldet das Skript „Das VSCodePack (ein
   eigenes VS Code für clawbook) ist noch nicht
   installiert." und fragt „Jetzt installieren? Dafür
   lädt das Skript VS Code (etwa 150 MB) direkt bei
   Microsoft. [J/n]" — mit **Enter** bestätigen. Das
   sehen Sie dabei:
   - „[1/4] Lade VS Code … direkt bei Microsoft (etwa
     150 MB)." — „Das dauert je nach Verbindung ein bis
     zehn Minuten – bitte nicht abbrechen und das Fenster
     offen lassen."
   - „[2/4] Prüfe die heruntergeladene Datei …" — das
     Skript vergleicht die Prüfsumme mit der Angabe von
     Microsoft und kontrolliert die digitale Signatur von
     `Code.exe`. Nur eine Datei, die wirklich von Microsoft
     stammt, wird weiterverwendet.
   - „[3/4] Entpacke VS Code. Das dauert ein bis drei
     Minuten …" — nach
     `%LOCALAPPDATA%\clawbook\vscode\clawbook\vscode-<version>`.
   - „[4/4] Richte VS Code ein …" — installiert die
     Erweiterungen Remote - SSH und tmux Sessions, setzt
     die Einstellungen (darunter die Erweiterungen für den
     Container, etwa Foam)
     und legt im Startmenü den Eintrag **„clawbook VS
     Code"** an: „Verknüpfung ‚clawbook VS Code' im
     Startmenü angelegt. Sie startet zuerst den Container
     und dann VS Code."
   - Zum Schluss grün: „VSCodePack bereit: VS Code … in …"
3. Das Skript meldet „Starte VS Code … und verbinde es
   mit clawbook (Ordner /home/student/source) …". VS Code
   öffnet sich in einem **eigenen Fenster**, schon
   verbunden mit `clawbook` und mit geöffnetem Ordner
   `/home/student/source`. Eine Frage nach dem
   Fingerabdruck des Hosts kommt meist nicht; falls doch:
   **Continue**.
4. Beim ersten Verbinden installiert VS Code seinen
   Server-Teil im Container (einige hundert Megabyte, in
   Ihrem Home-Verzeichnis; bleibt bei Aktualisierungen des
   Images erhalten). Unten links läuft ein Fortschritt;
   das dauert ein bis zwei Minuten.
5. Die Frage **„Vertrauen Sie den Autoren der Dateien in
   diesem Ordner? (Do you trust the authors …?)"** mit
   „Ja, ich vertraue den Autoren (Yes, I trust the
   authors)" beantworten. Es ist Ihr eigener Ordner. Haben
   Sie die Frage versehentlich weggeklickt, arbeitet
   VS Code im **eingeschränkten Modus (Restricted Mode)**
   — so steht es dann unten in der Leiste. Klicken Sie
   darauf und wählen Sie „Vertrauen (Trust)".
6. Links im Explorer sehen Sie das Beispielprojekt
   `samples/primer` — hier entstehen Ihre Projekte, nach
   dem Schema `~/source/<Bereich>/<Projekt>` (Abschnitt 8).
7. Terminal im Container: Menü „Terminal → Neues Terminal
   (New Terminal)". Es läuft im Container als `student`,
   genau wie `ssh clawbook`.

Unten links in VS Code steht jetzt „SSH: clawbook" — daran
erkennen Sie, dass Sie im Container arbeiten. Beim
nächsten Mal genügt wieder Menüpunkt [9] — oder, ohne
PowerShell, der Eintrag **„clawbook VS Code"** im
Startmenü: Er startet den Container und dann VS Code.

Haben Sie später mehrere VSCodePacks (je Kurs eines),
fragt [9] „Welches VS Code möchten Sie starten?" und
schlägt das zuletzt gestartete vor; Enter übernimmt den
Vorschlag. Im Startmenü hat dann jedes VSCodePack einen
eigenen Eintrag „clawbook VS Code – <Titel des Kurses>".
Nach einer Aktualisierung des Images wartet [9]
außerdem, bis die Kurse im Container wiederhergestellt
sind (höchstens 10 Minuten). Beides beschreibt
[Kurse und Technikpakete](kurse-und-pakete.md).

### Einrichten, aktualisieren, entfernen: Menüpunkt [10]

**[10] VSCodePacks einrichten** öffnet ein Untermenü:

```text
VSCodePacks – was möchten Sie tun?
  [1] alle passend zum Container einrichten oder aktualisieren (Vorgabe)
  [2] ein einzelnes VSCodePack einrichten oder aktualisieren
  [3] ein VSCodePack entfernen
  [0] zurück
Auswahl [1]
```

- **[1]** (Enter) richtet das Grundpack und je Kurs im
  Container ein VSCodePack ein oder bringt vorhandene auf
  den neuesten Stand — dieselben Schritte wie Schritt 2
  oben. Die Kursangaben kommen aus dem Container; ein
  angehaltener Container wird dafür gestartet. Am Ende
  meldet das Skript „… von … VSCodePacks sind bereit."
  und fragt „VS Code jetzt starten und mit clawbook
  verbinden? [J/n]"; Enter startet VS Code wie bei [9].
- **[2]** zeigt eine Liste („Welches VSCodePack möchten
  Sie einrichten oder aktualisieren?") und richtet nur
  das gewählte ein.
- **[3]** entfernt ein VSCodePack samt seinen
  Erweiterungen, Einstellungen und seinem
  Startmenü-Eintrag. Das Skript fragt vorher nach; nur
  `j` entfernt es.
- **[0]** führt zurück ins Hauptmenü.

Das VS Code aus dem VSCodePack aktualisiert sich nicht von
selbst. Wählen Sie dafür gelegentlich [10] und dann [1] —
etwa, wenn **[6] Status anzeigen** die Zeile „Neuestes
VS Code: … – aktualisieren mit Menüpunkt [10]" zeigt.
Schließen Sie vorher alle VS-Code-Fenster. Das Skript lädt
die neue Version, Ihre Erweiterungen und Einstellungen
ziehen um („Ihre Erweiterungen und Einstellungen sind in
die neue Version umgezogen."), und die vorige Version
bleibt als Rückfall liegen; ältere räumt das Skript weg.
Ist die installierte Version schon die neueste, gleicht
[10] nur Erweiterungen und Einstellungen ab.

### Ausweichweg: VS Code selbst installieren

Wenn das VSCodePack auf Ihrem Rechner nicht geht (zum
Beispiel, weil die Hochschule den Download bei Microsoft
sperrt) oder Sie schon ein eigenes VS Code nutzen und
dabei bleiben wollen, verbinden Sie es von Hand. Das
Verwaltungs-Skript hat dafür alles vorbereitet: Der Host
`clawbook` steht in Ihrer SSH-Config.

1. VS Code installieren, falls noch nicht geschehen
   (<https://code.visualstudio.com>, „User Installer",
   braucht keine Administrator-Rechte).
2. Die Erweiterung **Remote - SSH** installieren: links
   die Ansicht „Erweiterungen (Extensions)" öffnen
   (Symbol mit den vier Quadraten oder `Strg+Umschalt+X`),
   nach `Remote - SSH` suchen, die Erweiterung von
   Microsoft wählen, „Installieren (Install)". Ist der
   Marktplatz auf Ihrem Rechner gesperrt (vorinstalliertes
   VS Code der Hochschule), wenden Sie sich an die
   Betreuung Ihrer Lehrveranstaltung.
3. Befehlspalette öffnen (`F1` oder `Strg+Umschalt+P`),
   **Remote-SSH: Mit Host verbinden… (Connect to Host…)**
   wählen und `clawbook` anklicken. VS Code nutzt den
   Eintrag, den das Skript in die SSH-Config geschrieben
   hat.
4. Es öffnet sich ein **neues Fenster**. Beim ersten Mal
   fragt VS Code unter Umständen nach dem Betriebssystem
   des Ziels — **Linux** — und ob Sie den Fingerabdruck
   des Hosts annehmen wollen — **Continue**. Dann
   installiert es seinen Server-Teil im Container (einige
   hundert Megabyte, in Ihrem Home-Verzeichnis; bleibt bei
   Aktualisierungen erhalten). Unten links läuft ein
   Fortschritt; das dauert beim ersten Mal ein bis zwei
   Minuten.
5. **Ordner öffnen**: Menü „Datei → Ordner öffnen…
   (File → Open Folder…)". Oben erscheint ein Eingabefeld
   mit einem Pfad; dort `/home/student/source` eintragen
   und mit „OK" bestätigen. Darin liegt anfangs nur das
   Beispielprojekt `samples/primer` — hier entstehen
   Ihre Projekte.
6. Die Frage **„Vertrauen Sie den Autoren der Dateien in
   diesem Ordner? (Do you trust the authors …?)"** mit
   „Ja, ich vertraue den Autoren (Yes, I trust the
   authors)" beantworten. Es ist Ihr eigener Ordner.
7. Terminal im Container: Menü „Terminal → Neues Terminal
   (New Terminal)". Es läuft im Container als `student`,
   genau wie `ssh clawbook`.

Auch hier steht unten links „SSH: clawbook". Beim nächsten
Mal reichen Schritt 3 und „Datei → Zuletzt verwendet
öffnen (Open Recent)". Denken Sie daran, den Container
vorher zu starten (Befehl aus Abschnitt 2, Enter).

Haben Sie einen Kurs installiert, der weitere
Erweiterungen vorsieht (zum Beispiel für Java), kommen
sie mit dem VSCodePack des Kurses automatisch; auf diesem
Ausweichweg installieren Sie sie selbst. Welche
Werkzeuge ein Kurs mitbringt, steht in
[Kurse und Technikpakete](kurse-und-pakete.md),
Abschnitt 8.

## 6. Den Bildschirm des Containers sehen

Der Container hat einen eigenen grafischen Bildschirm. Sie
brauchen ihn nur selten: für **Anmeldungen im Browser**,
die ein Werkzeug **im Container** öffnet (zum Beispiel
NotebookLM — die meisten Werkzeuge nutzen stattdessen
Ihren Browser unter Windows, siehe [Setup](setup/README.md)),
oder wenn ein Agent Ihnen eine Webseite zeigen will.

1. Unter Windows das Programm „Remotedesktopverbindung"
   starten — am schnellsten in PowerShell:

   ```powershell
   mstsc /v:localhost:3390
   ```

2. Die **Zertifikatsfrage** mit „Ja" beantworten. Das
   Zertifikat hat der Container beim ersten Start selbst
   ausgestellt; Windows kennt es deshalb nicht. Es sichert
   nur die Verbindung zwischen Ihrem Windows und Ihrem
   Container auf demselben Rechner.
3. Ein Passwort gibt es nicht. Fragt Windows trotzdem nach
   Benutzername und Passwort: Abbrechen und erneut
   verbinden; hilft das nicht, melden Sie sich bei der
   Betreuung Ihrer Lehrveranstaltung.

Warum kein Passwort in Ordnung ist: Der Bildschirm ist nur
unter `127.0.0.1` erreichbar, also nur von dem Rechner aus,
auf dem der Container läuft — nicht aus dem Netz. Und im
Container gibt es nichts, was nicht Ihnen gehört: nur die
Anmeldungen, die Sie selbst dort einrichten. **Nicht
geeignet** ist das für Rechner, an denen gleichzeitig
andere Personen angemeldet sind (Terminalserver, geteilte
Sitzungen): Dort könnte jeder Angemeldete `localhost:3390`
öffnen. Nutzen Sie den Bildschirm dann nicht oder fragen
Sie die Betreuung.

Oben in der Leiste finden Sie zwei Symbole: **Chromium**
(der Browser) und ein **Terminal**. Beide laufen als
`student`. Wenn Sie das Remotedesktop-Fenster schließen,
trennen Sie nur die Anzeige; Browser und Container laufen
weiter.

## 7. Der Austauschordner

`%USERPROFILE%\clawbook\standard\austausch` unter
Windows ist im Container `~/austausch`. Was Sie dort ablegen, sehen beide
Seiten — in beide Richtungen. Er ist gedacht für
gelegentliche Übergaben: eine PDF für den Agenten, ein
Ergebnis für eine Abgabe. Löschen Sie den Windows-Ordner
nicht; im Container erschiene `~/austausch` dann leer.

Ihre Projekte gehören **nicht** in den Austauschordner,
sondern nach `~/source` im Home-Volume. Gründe: Im
Austauschordner sind Dateizugriffe aus dem Container
vielfach langsamer, Linux-Dateirechte lassen sich dort
nicht setzen, und Werkzeuge, die auf Dateiänderungen
reagieren (Entwicklungsserver, Tests im Watch-Modus),
bekommen Änderungen von der Windows-Seite nicht mit.

## 8. Erste Schritte im Container

Im Container hilft Ihnen der Befehl `clawbook`. Ohne
Zusatz öffnet er das Menü aus Abschnitt 4 (bei
`ssh clawbook` kommt es von selbst):

- **1 Status** — Build des Images, laufende Dienste und
  wie voll Ihr Home-Verzeichnis ist.
- **2 Werkzeuge prüfen** — eine Tabelle mit allen
  Werkzeugen und ihren Versionen.
- **3 Schlüssel anzeigen** — der SSH-Schlüssel des
  Containers; von dort aus auch ein neues Schlüsselpaar
  (dann neu bei GitHub hinterlegen, siehe
  [Setup: GitHub](setup/github.md)).
- **4 Stand anzeigen** und **5 Stand schreiben** — was
  im Container installiert ist; das Verwaltungs-Skript
  speichert diesen Stand beim Sichern selbst (siehe
  [Pflege](pflege.md)).
- **6 Pakete und Kurse** — Werkzeuge für eine
  Lehrveranstaltung hinzufügen oder entfernen, siehe
  [Kurse und Technikpakete](kurse-und-pakete.md).
- **7 GitHub anmelden** bzw. **GitHub-Anmeldung
  prüfen** — je nachdem, ob Sie schon angemeldet sind.
- **8** — das Menü beim Anmelden per SSH ab- oder
  wieder einschalten.
- **9 NotebookLM-Anmeldung prüfen und anmelden** — ob
  Sie bei NotebookLM angemeldet sind; repariert eine
  unvollständige Anmeldung und bietet die Anmeldung an,
  wenn sie fehlt (siehe
  [Setup: Google](setup/google.md)).
- **10 Agenten-Ausstattung (MCP-Server, Skills,
  Schlüssel)** — was clawbook bei welchem Agenten
  eingetragen hat, erneut abgleichen und Schlüssel etwa
  für Stitch hinterlegen (siehe
  [Agenten-Ausstattung](agenten-ausstattung.md)).

Prüfen Sie zuerst, ob alle Werkzeuge da sind: Menüpunkt
2 oder direkt

```bash
clawbook check
```

Steht in der Tabelle irgendwo `FEHLT`, stimmt etwas mit
dem Image nicht — melden Sie es bei der Betreuung Ihrer
Lehrveranstaltung. Der ältere Befehl `clawbook-check`
funktioniert weiterhin und tut dasselbe. `clawbook --help`
zeigt alle Befehle.

Ihre Projekte liegen unter `~/source`, geordnet nach
Bereichen: `~/source/<Bereich>/<Projekt>`, jedes Projekt
ein eigenes Git-Repository. Ein erstes Beispiel ist schon
da: `~/source/samples/primer` im Bereich `samples` — dort
können Sie gefahrlos ausprobieren. Weitere Bereiche wie
`github` (eigene Projekte) oder `sandbox` (Experimente)
richtet der WorkspaceManager beim ersten Start ein. Er
legt neue Projekte mit dem Befehl `wsm` in dieser
Struktur an und startet Agenten darin; `wsm --help`
zeigt seine Möglichkeiten. Melden Sie sich vor dem
ersten `wsm` bei GitHub an (Abschnitt 4): `wsm`
übernimmt dabei Ihren GitHub-Namen. Sind Sie noch
nicht angemeldet, fragt `wsm` beim ersten Start zuerst
danach.

Die KI-Werkzeuge sind installiert, aber noch nicht
angemeldet — die Zugänge gehören Ihnen und kommen nicht
aus dem Image. Wie Sie jeden Account anlegen und jedes
Werkzeug anmelden, steht im [Setup](setup/README.md). Das
ist der nächste Schritt.

## Wenn etwas nicht geht

Das Skript schreibt alles, was es tut, in ein Protokoll
unter `%LOCALAPPDATA%\clawbook\logs\` und nennt den Pfad
am Anfang jedes Laufs und bei jeder Fehlermeldung. Ihren
privaten Schlüssel schwärzt es darin („[privater Schlüssel
entfernt]"), Sie dürfen das Protokoll also an die
Betreuung schicken — werfen Sie trotzdem vorher kurz einen
Blick hinein. Bei einem Fehler bleibt das Fenster offen
(„Zum Beenden Enter drücken"), damit Sie die Meldung
lesen können.

### Start und Verbindung

- **Rote Meldung sofort nach dem Einfügen des Befehls**
  (Skripte gesperrt, Virenschutz, kein Zugriff auf
  GitHub) — siehe Abschnitt 1, „Wenn die Hochschule etwas
  blockiert".
- **„WSL (Windows-Subsystem für Linux) ist auf diesem
  Rechner nicht installiert."** — das Skript empfiehlt
  dann `wsl --install`; das kann Administrator-Rechte
  brauchen. Folgen Sie Abschnitt 1, „WSL zu Hause
  installieren" (dort mit `--no-distribution`, das spart
  Platz; beides führt zum Ziel).
- **Der erste Start bricht mit
  `HCS_E_SERVICE_NOT_AVAILABLE` ab** (eigener Rechner,
  auf dem WSL schon vorhanden war und nur mit
  `wsl --update` aktualisiert wurde) — das
  Windows-Feature „VirtualMachinePlatform" fehlt.
  Einschalten als Administrator mit
  `dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart`,
  dann Windows neu starten. Ist das Feature schon
  eingeschaltet, prüfen Sie, ob die Virtualisierung im
  BIOS/UEFI eingeschaltet ist. Einzelheiten in
  Abschnitt 1, „WSL zu Hause installieren".
- **„Ihre WSL-Version ist zu alt: wslc …, nötig ist
  mindestens 3.0.1."** — das Skript fragt „Jetzt mit
  ‚wsl --update' aktualisieren? Das geht ohne
  Administrator-Rechte. [J/n]": Bestätigen Sie mit Enter,
  das Skript macht danach von selbst weiter (wenn nicht,
  siehe der nächste Eintrag). Dasselbe gilt für „WSL ist
  installiert, aber zu alt: Das Werkzeug wslc
  (WSL-Container) fehlt noch."
- **Das Skript meldet nach `wsl --update` weiter, WSL sei
  zu alt, oder `wsl --update` sagt, die neueste Version
  sei bereits installiert** — ein schon offenes
  PowerShell-Fenster kennt neu installierte Programme oft
  noch nicht. Das Skript öffnet dann selbst ein neues
  Fenster; erscheint keines, öffnen Sie selbst eines und
  führen Sie den Befehl aus Abschnitt 2 dort aus.
- **„Der OpenSSH-Client (Befehl ssh) fehlt auf diesem
  Rechner."** — fügen Sie den OpenSSH-Client hinzu, siehe
  Abschnitt 1.
- **„Der Container braucht länger als sonst. Warten Sie
  eine Minute und wählen Sie dann im Menü [1] ‚starten und
  verbinden'."** — tun Sie genau das: eine Minute warten,
  den Befehl erneut ausführen, Enter. Der Container läuft
  im Hintergrund meist schon an. Bleibt die Meldung beim
  zweiten Mal, schicken Sie das Protokoll an die
  Betreuung.
- **„Port 2222 ist schon von einem anderen Programm
  belegt. clawbook braucht die Ports 2222 (SSH) und 3390
  (Remotedesktop). Beenden Sie das andere Programm oder
  starten Sie Windows neu und versuchen Sie es dann
  erneut."** (oder
  dasselbe für Port 3390) — ein anderes Programm oder ein
  zweiter Benutzer auf demselben Rechner nutzt den Port.
  Beenden Sie die anderen Programme oder starten Sie
  Windows neu und versuchen Sie es dann erneut; hilft das
  nicht, fragen Sie die Betreuung.
- **„Erkannt: Die WSL-Umgebung hat gerade keine
  Namensauflösung (nameserver 0.0.0.0)."** — erscheint,
  wenn der Download des Images scheitert und die
  WSL-Umgebung nach einem VPN-Wechsel (zum Beispiel mit
  WireGuard) kein Netz mehr hat. Trennen Sie das VPN und
  prüfen Sie seine Konfiguration (eine Sperre für Verkehr
  außerhalb des Tunnels blockiert auch WSL). Hilft das
  nicht, starten Sie Windows neu und führen Sie den Befehl
  aus Abschnitt 2 erneut aus.
- **`ssh clawbook` meldet „Connection refused"** — der
  Container läuft nicht. Führen Sie den Befehl aus
  Abschnitt 2 aus und drücken Sie Enter. Nach dem
  Abmelden oder einem Neustart von Windows ist das immer
  nötig, siehe [Pflege](pflege.md), Abschnitt 1.
- **`ssh clawbook` fragt nach einem Passwort** — der
  Schlüssel unter Windows passt nicht zum Container.
  Wählen Sie im Menü **[5] SSH für VS Code neu
  einrichten**; das schreibt Schlüssel und Config neu.
- **„Could not resolve hostname clawbook"** — der Eintrag
  in `%USERPROFILE%\.ssh\config` fehlt. Ebenfalls Menü [5].
- **Warnung „REMOTE HOST IDENTIFICATION HAS CHANGED"** —
  der Container hat einen anderen Fingerabdruck als beim
  letzten Mal (passiert nur, wenn er außerhalb des Skripts
  neu angelegt wurde). Löschen Sie die Datei
  `%USERPROFILE%\.ssh\known_hosts_clawbook` und wählen
  Sie dann Menü [5].
- **Remotedesktop zeigt nur Schwarz oder bricht ab** —
  warten Sie ein paar Sekunden und verbinden Sie sich
  erneut; der Bildschirm startet kurz nach SSH. Prüfen
  Sie, ob der Container läuft (`ssh clawbook` geht).
- **Alles ist sehr langsam** — liegen Ihre Dateien in
  `~/austausch` statt in `~/source`? Siehe Abschnitt 7.

### VS Code und VSCodePack

- **„Ich konnte bei Microsoft nicht nachsehen, welche
  VS-Code-Version die neueste ist."** oder **„Der Download
  von VS Code ist fehlgeschlagen."** — prüfen Sie die
  Internetverbindung und wählen Sie [9] (oder [10])
  erneut. Klappt es auch an einer stabilen Verbindung
  nicht, sperrt vermutlich die Hochschule die
  Download-Server von Microsoft: Notieren Sie die Meldung,
  fragen Sie die Betreuung und nehmen Sie einstweilen den
  Ausweichweg aus Abschnitt 5.
- **„Die Kursbeschreibung für ‚clawbook' ließ sich nicht
  laden. Prüfen Sie die Internetverbindung und versuchen
  Sie es dann erneut."** — das Skript braucht eine kleine
  Beschreibung (welche Erweiterungen und Einstellungen
  das VSCodePack bekommt). Es holt sie aus dem laufenden
  Container und ersatzweise von GitHub; beides hat nicht
  geklappt. Starten Sie den Container mit [1] und wählen
  Sie [9] oder [10] erneut.
- **„Die heruntergeladene Datei ist beschädigt (die
  Prüfsumme stimmt nicht). Sie wurde gelöscht."** —
  der Download ist unterwegs kaputtgegangen. Wählen Sie
  einfach noch einmal [9] oder [10].
- **„Code.exe trägt keine gültige Signatur von Microsoft.
  Die entpackten Dateien wurden wieder gelöscht."** —
  die entpackte Datei stammt nicht nachweislich von
  Microsoft; das Skript installiert sie absichtlich
  nicht. Versuchen Sie es später erneut. Kommt die
  Meldung wieder, verändert vermutlich ein Proxy oder
  Virenschutz den Download — fragen Sie die Betreuung und
  nehmen Sie einstweilen den Ausweichweg.
- **„Zu wenig Platz in …: VS Code braucht etwa 1 GB, frei
  sind … GB."** — schaffen Sie auf dem Laufwerk mit
  `%LOCALAPPDATA%` Platz (Papierkorb leeren, Downloads
  aufräumen) und wählen Sie [9] oder [10] erneut.
- **„VS Code aus dem VSCodePack läuft noch (…). Schließen
  Sie alle VS-Code-Fenster und versuchen Sie es dann
  erneut."** — beim Aktualisieren muss VS Code
  geschlossen sein. Schließen Sie alle VS-Code-Fenster
  und wählen Sie dann [10]. Dasselbe gilt für „Ihre
  VS-Code-Daten lassen sich gerade nicht verschieben:
  Ein Programm greift noch darauf zu." und „Ihre
  VS-Code-Daten liegen unverändert in …, die alte
  Version bleibt nutzbar.": Ihre Einstellungen sind
  unverändert, nur der Umzug in die neue Version wartet.
- **„Hinweis: VS Code aus dem VSCodePack läuft gerade.
  Neue Einstellungen wirken nach einem Neustart von
  VS Code."** — kein Fehler: Schließen Sie VS Code einmal
  und starten Sie es wieder.
- **„Nicht alle Erweiterungen ließen sich installieren.
  Wählen Sie später noch einmal Menüpunkt [10]."** — der
  Marktplatz von VS Code war nicht erreichbar. Wiederholen
  Sie [10] später; ohne Remote - SSH kommt keine
  Verbindung zustande. Bleibt es dabei, ist der
  Marktplatz vermutlich gesperrt — fragen Sie die
  Betreuung.
- **„Die Verknüpfung im Startmenü ließ sich nicht
  anlegen."** — kein Problem: Starten Sie VS Code dann
  immer über Menüpunkt [9].
- **VS Code bleibt beim Verbinden hängen** — prüfen Sie
  zuerst, ob `ssh clawbook` in PowerShell geht. Wenn ja:
  Öffnen Sie in VS Code die Befehlspalette (`F1`), führen
  Sie „Remote-SSH: VS Code Server auf Host beenden… (Kill
  VS Code Server on Host…)" aus und verbinden Sie sich
  erneut ([9] oder, beim Ausweichweg, „Mit Host
  verbinden…").
- **VS Code öffnet sich, aber unten links steht nicht
  „SSH: clawbook"** — die Verbindung ist nicht zustande
  gekommen. Schließen Sie das Fenster, prüfen Sie, ob
  `ssh clawbook` geht (sonst Menü [5]), und wählen Sie
  dann [9] erneut.
- **Unten in der Leiste steht „Eingeschränkter Modus
  (Restricted Mode)"** — die Vertrauensfrage wurde
  weggeklickt. Klicken Sie darauf und wählen Sie
  „Vertrauen (Trust)" (Abschnitt 5, Schritt 5).

## Anhang: Ohne WSLC — mit podman in einer WSL-Distribution

**Nur für Fortgeschrittene oder auf Anweisung der
Betreuung.** Dies ist ein Ausweichweg für den Fall, dass
WSLC auf Ihrem Rechner nicht geht oder nicht erlaubt ist.
Das Verwaltungs-Skript und sein Menü nutzen Sie dann
nicht; Sie geben alle Befehle selbst ein, und die
[Pflege-Anleitung](pflege.md) gilt nur sinngemäß. Auch das
VSCodePack gibt es auf diesem Weg nicht; für VS Code
nehmen Sie den Ausweichweg aus Abschnitt 5. Kurse und
Technikpakete fügen Sie hier nur im Container hinzu,
mit `clawbook pakete` (nach `ssh clawbook`); Menüpunkt
[11] und VSCodePacks je Kurs gibt es auf diesem Weg
nicht, die Erweiterungen eines Kurses installieren Sie
selbst ([Kurse und Technikpakete](kurse-und-pakete.md)). Für den
Normalfall gilt die Anleitung oben. Wenn Sie unsicher
sind, fragen Sie die Betreuung Ihrer Lehrveranstaltung,
bevor Sie hier anfangen.

Sie brauchen eine WSL-Distribution (zum Beispiel Debian
oder Ubuntu) in WSL 2 und darin das Passwort Ihres
Linux-Benutzers (für `sudo`). Prüfen in PowerShell mit
`wsl --list --verbose`; eine Zeile mit `VERSION 2` genügt.

**podman installieren** — in der WSL-Distribution (zum
Beispiel „Debian" im Startmenü):

```bash
sudo apt update
sudo apt install -y podman
podman --version
```

Das `sudo` betrifft nur die Linux-Distribution; unter
Windows brauchen Sie dafür keine Rechte. Damit die
Dateifreigabe (Samba, Port 445) als normaler Benutzer
funktioniert, einmalig erlauben:

```bash
echo 'net.ipv4.ip_unprivileged_port_start=445' \
  | sudo tee /etc/sysctl.d/90-clawbook.conf
sudo sysctl --system
```

**Volume anlegen und Container starten** (im Hintergrund,
damit Ihr Terminal frei bleibt):

```bash
podman volume create clawbook-home
podman run -d --name clawbook \
  -p 127.0.0.1:2222:22 \
  -p 127.0.0.1:3390:3389 \
  -p 445:445 \
  -v clawbook-home:/home/student \
  ghcr.io/schlingensiepen/clawbook-lehre:latest
```

`-p 127.0.0.1:2222:22` macht SSH unter `localhost:2222`
erreichbar, `-p 127.0.0.1:3390:3389` den Bildschirm unter
`localhost:3390`, `-p 445:445` die Dateifreigabe;
`-v clawbook-home:/home/student` legt Ihr Home ins
Volume.

**Schlüssel und Passwort finden:** Beim Start schreibt der
Container einen Kasten mit den Verbindungsdaten, Ihrem
**privaten SSH-Schlüssel** und dem **Passwort für die
Dateifreigabe** in sein Protokoll. Anzeigen mit:

```bash
podman logs clawbook
```

**SSH einrichten:** Den Schlüssel vollständig (von
`-----BEGIN OPENSSH PRIVATE KEY-----` bis
`-----END OPENSSH PRIVATE KEY-----`) unter Windows als
Datei `%USERPROFILE%\.ssh\clawbook` speichern und in
`%USERPROFILE%\.ssh\config` denselben Block eintragen, den
sonst das Skript schreibt:

```text
Host clawbook
  HostName 127.0.0.1
  Port 2222
  User student
  IdentityFile ~/.ssh/clawbook
  IdentitiesOnly yes
  StrictHostKeyChecking accept-new
  UserKnownHostsFile ~/.ssh/known_hosts_clawbook
```

Danach gehen `ssh clawbook`, VS Code (Abschnitt 5,
Ausweichweg) und der Bildschirm (Abschnitt 6) wie oben
beschrieben.

**Dateien im Windows-Explorer:** Das Home ist als
Windows-Freigabe erreichbar — über die IP-Adresse der
WSL-Distribution, denn Port 445 auf `localhost` belegt
Windows selbst. In WSL `hostname -I` eingeben; die erste
Adresse (zum Beispiel `172.27.112.5`) im Explorer als
`\\172.27.112.5\student` öffnen, Benutzer `student`,
Passwort aus `podman logs clawbook`. Die Adresse kann sich
nach einem Neustart von Windows ändern.

**Anhalten und starten:** `podman stop clawbook` hält den
Container an, `podman start clawbook` startet ihn wieder.
Nach einem Neustart von Windows ist `podman start clawbook`
nötig.

**Neues Image:** `podman pull …:latest`, dann
`podman rm -f clawbook` und den `podman run`-Befehl von
oben erneut ausführen — das Volume und damit Ihr Stand
bleiben.

**Sichern und mitnehmen** — die Datei landet im aktuellen
Verzeichnis; nehmen Sie dasselbe Namensschema wie das
Skript, damit beide Wege zusammenpassen:

```bash
podman volume export clawbook-home --output home-2026-10-05-120000.tar
# auf einem anderen Rechner:
podman volume create clawbook-home
podman volume import clawbook-home home-2026-10-05-120000.tar
```

Das Archiv enthält Ihre Logins und Ihren privaten
Schlüssel — behandeln Sie es wie ein Passwort.

**Wenn etwas nicht geht (podman-Weg):** „Port 445 nicht
erlaubt" → die `sysctl`-Einstellung oben fehlt. Explorer
findet die Freigabe nicht → IP mit `hostname -I` prüfen,
läuft der Container (`podman ps`)? Warnung „REMOTE HOST
IDENTIFICATION HAS CHANGED" → tritt nur nach einem neuen
Volume auf; die Datei
`%USERPROFILE%\.ssh\known_hosts_clawbook` löschen.
