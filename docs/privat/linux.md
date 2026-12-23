# Linux: clawbook auf dem eigenen Rechner

Stand: 2026-12-23

**Vom Projekt nicht getestet.** Das Image ist für Windows mit
WSLC gebaut und wird dort geprüft. Unter Linux läuft es
nativ — ohne virtuelle Maschine, mit denselben Dateirechten
wie Ihr Benutzer. Wann sich dieser Weg lohnt, steht in der
[Übersicht](README.md).

Sie haben zwei Möglichkeiten:

- **Docker** (Abschnitt 2) — ein Dienst mit Systemrechten;
  Autostart des Containers per Neustart-Richtlinie.
  Einfach, aber: Wer `docker` aufrufen darf, hat damit
  Root-Rechte auf dem Rechner.
- **podman** (Abschnitt 3) — läuft „rootless“ als Ihr
  Benutzer, kein Dienst mit Systemrechten; Autostart über
  systemd („Quadlet“). Mehr Einrichtung, und **dieser Weg
  ist besonders ungetestet**: Das Image startet als root
  (Prozess-Verwalter, SSH, Bildschirm, Samba), und das
  Zusammenspiel mit rootless podman haben wir nicht
  ausprobiert.

Die Abschnitte ab 4 gelten für beide. Voraussetzungen:
ein x86-64-Rechner (`uname -m` zeigt `x86_64`; das Image
gibt es nur für `linux/amd64`), eine gängige Distribution
mit systemd, mindestens 20 GB frei.

Wo Sie welchen Befehl eingeben: Befehle in `bash`-Blöcken
laufen **auf Ihrem Rechner**, solange nichts anderes
dabeisteht. Nach `ssh clawbook` sind Sie **im Container**;
das erkennen Sie an der Eingabeaufforderung `student@…:~$`.
Mit `exit` sind Sie wieder auf Ihrem Rechner.

## 1. Entscheiden: Projekte im Volume oder als Ordner?

Im Hauptweg liegen Ihre Projekte im Home-Volume, weil
Windows-Ordner im Container langsam sind und keine
Linux-Dateirechte kennen. Unter Linux fällt beides weg:
Ein **Ordner Ihres Rechners** im Container ist genauso
schnell wie das Volume, und die Rechte stimmen, wenn die
Benutzernummern passen. Sie können also `~/source` auf
Ihrem Rechner direkt als `/home/student/source`
einbinden — dann sehen und bearbeiten Sie Ihre Projekte
auch außerhalb des Containers, mit jedem Programm.

**Nur den Projektordner einhängen, nie Ihr ganzes Home.**
Im Container laufen KI-Agenten mit vollen Schreibrechten
und passwortlosem `sudo`. Was Sie einhängen, können sie
ändern und löschen. `~/source` ist dafür gedacht;
`~/.ssh`, Dokumente oder Ihr Home insgesamt nicht.

Der Benutzer `student` im Container hat die
**Benutzernummer (UID) 1000**. Prüfen Sie Ihre eigene:

```bash
id -u
```

- **1000** (der erste angelegte Benutzer auf den meisten
  Distributionen): Mit Docker passen die Rechte direkt.
  Mit podman brauchen Sie zusätzlich `--userns=keep-id`
  (siehe Abschnitt 3; der Befehl dort enthält es).
- **Eine andere Nummer:** Mit podman geht es trotzdem —
  `--userns=keep-id:uid=1000,gid=1000` bildet Ihren
  Benutzer auf `student` ab. Mit Docker gehören die
  Dateien im Ordner dann einem anderen Benutzer als Ihnen;
  lassen Sie den Ordner weg und bleiben Sie beim Volume.

Das **Home selbst** bleibt in jedem Fall im Volume
`clawbook-home` — dort liegen Anmeldungen und Schlüssel,
und so bleibt die Sicherung zum Hauptweg kompatibel.

## 2. Weg A: Docker

### Installieren

Am einfachsten ist das Paket Ihrer Distribution; unter
Debian und Ubuntu heißt es `docker.io`:

```bash
sudo apt update
sudo apt install docker.io
sudo systemctl enable --now docker
```

Es ist meist etwas älter als Dockers eigene Pakete; für
clawbook reicht es. Wollen Sie die aktuelle Fassung,
folgen Sie der Anleitung für Ihre Distribution unter
<https://docs.docker.com/engine/install/> (Dockers
Paket-Repository; die Pakete heißen dann `docker-ce`,
`docker-ce-cli`, `containerd.io`). Fedora: `sudo dnf
install docker` bzw. ebenfalls die Docker-Anleitung.

Damit Sie `docker` ohne `sudo` aufrufen können, nehmen Sie
sich in die Gruppe `docker` auf. Die Mitgliedschaft gilt
ab der nächsten Anmeldung; für die laufende Sitzung hilft
`newgrp docker`:

```bash
sudo usermod -aG docker "$USER"
newgrp docker
docker version
```

**Hinweis von Docker:** Die Gruppe `docker` gewährt
„root-level privileges“. Auf Ihrem eigenen Rechner ist
das vertretbar, auf einem geteilten nicht.

Nehmen Sie **Docker Engine**, nicht „Docker Desktop for
Linux“: Letzteres startet eine zusätzliche virtuelle
Maschine, die hier nur bremst.

### Container anlegen und starten

```bash
mkdir -p ~/source
docker volume create clawbook-home
docker run -d --name clawbook \
  --restart unless-stopped \
  -p 127.0.0.1:2222:22 \
  -p 127.0.0.1:3390:3389 \
  -p 127.0.0.1:4445:445 \
  -v clawbook-home:/home/student \
  -v "$HOME/source:/home/student/source" \
  ghcr.io/schlingensiepen/clawbook-lehre:latest
```

Was die Teile bedeuten:

- `docker volume create clawbook-home` — das Home-Volume;
  `-v clawbook-home:/home/student` hängt es als Home ein.
  **Diese Zeile ist die wichtigste:** Das Image bringt
  kein eigenes Volume mit. Vergessen Sie sie, liegt Ihr
  Home im Container selbst und ist beim nächsten
  `docker rm` weg.
- `-d` — läuft im Hintergrund.
- `--restart unless-stopped` — die **Neustart-Richtlinie**:
  Docker startet den Container beim Systemstart wieder,
  außer Sie haben ihn selbst mit `docker stop` angehalten.
- `-p 127.0.0.1:2222:22` — SSH unter `localhost:2222`;
  `-p 127.0.0.1:3390:3389` — der Bildschirm unter
  `localhost:3390`; `-p 127.0.0.1:4445:445` — die
  Dateifreigabe Samba unter `localhost:4445`. Alle nur von
  Ihrem Rechner aus erreichbar; den Bildschirm (ohne
  Passwort) niemals auf anderen Adressen veröffentlichen.
  Samba ist optional — Zeile weglassen und
  `-e CLAWBOOK_SAMBA=0` mitgeben, wenn Sie sie nicht
  wollen. Beachten Sie: Die Freigabe zeigt das **ganze
  Home** von `student`, auch Anmeldungen und Schlüssel;
  mit dem Ordner aus Abschnitt 1 brauchen Sie sie kaum.
- `-v "$HOME/source:/home/student/source"` — Ihr Ordner
  `~/source` als Projektordner im Container (Abschnitt 1).
  Weglassen, wenn Sie beim Volume bleiben. Auf Fedora und
  anderen Systemen mit SELinux `:Z` anhängen
  (`…:/home/student/source:Z`), sonst darf der Container
  nicht hinein. `:Z` ändert die SELinux-Kennzeichnung
  aller Dateien im Ordner — **niemals** an Ihr Home oder
  einen Systemordner hängen.

Weiter mit Abschnitt 4.

## 3. Weg B: podman (ungetestet)

### Installieren

podman ist in den meisten Distributionen enthalten:

```bash
sudo apt install podman        # Debian, Ubuntu
sudo dnf install podman        # Fedora
podman --version
```

Sie brauchen **podman ab 4.6** — ab dieser Version kennt
Quadlet (der Autostart über systemd) den Eintrag
`UserNS=`. Das haben Debian 13 (5.4), Ubuntu ab 24.04
(4.9) und Fedora. **Debian 12 hat podman 4.3** ohne
Quadlet: Nehmen Sie dort den Docker-Weg (Abschnitt 2).

Rootless braucht Subuid-Bereiche für Ihren Benutzer;
die Pakete legen sie normalerweise an (`grep "$USER"
/etc/subuid` zeigt eine Zeile). Fehlt sie:
`sudo usermod --add-subuids 100000-165535
--add-subgids 100000-165535 "$USER"`.

### Zum Ausprobieren: von Hand starten

```bash
mkdir -p ~/source
podman volume create clawbook-home
podman run -d --name clawbook \
  --userns=keep-id:uid=1000,gid=1000 \
  --user root \
  -p 127.0.0.1:2222:22 \
  -p 127.0.0.1:3390:3389 \
  -p 127.0.0.1:4445:445 \
  -v clawbook-home:/home/student \
  -v "$HOME/source:/home/student/source" \
  ghcr.io/schlingensiepen/clawbook-lehre:latest
```

Die Teile bedeuten dasselbe wie bei Docker (Abschnitt 2),
mit drei Unterschieden:

- `--userns=keep-id:uid=1000,gid=1000` — rootless podman
  gibt dem Container eigene Benutzernummern; ohne diese
  Option wäre `student` im Container auf Ihrem Rechner
  ein fremder Benutzer und dürfte nicht in `~/source`
  schreiben. Mit der Option ist `student` = Sie. Bleiben
  Sie beim Volume ohne Ordner, können Sie die Option (und
  `--user root`) weglassen.
- `--user root` — `keep-id` lässt den Startprozess sonst
  als Ihr Benutzer laufen („the init process within the
  container will run under the current user's UID … unless
  you explicitly set `--user`“, podman-Dokumentation). Das
  Image muss aber als root starten: Der Prozess-Verwalter
  startet SSH, Bildschirm und Samba. „root“ ist hier nur
  root **im Container**; auf Ihrem Rechner bleibt es Ihr
  Benutzer.
- **Kein `--restart`:** Bei rootless podman startet die
  Neustart-Richtlinie den Container nach einem Neustart
  des Rechners nicht zuverlässig; podman selbst rät für
  den Autostart zu systemd. Das richten Sie im nächsten
  Schritt ein.

Auf Fedora und anderen SELinux-Systemen beim Ordner `:Z`
anhängen (nur dort, nie am Home). Ports über 1024 sind
rootless kein Problem.

### Autostart mit Quadlet

Quadlet ist podmans Verbindung zu systemd: Sie beschreiben
den Container in einer kleinen Datei, systemd startet ihn
beim Hochfahren bzw. bei der Anmeldung und startet ihn
neu, wenn er abstürzt. Wenn Sie den Container oben von
Hand gestartet haben, erst entfernen: `podman stop
clawbook && podman rm clawbook` (das Volume bleibt).

Datei `~/.config/containers/systemd/clawbook.container`
anlegen:

```ini
[Unit]
Description=clawbook - Arbeitsrechner fuer KI-Agenten

[Container]
Image=ghcr.io/schlingensiepen/clawbook-lehre:latest
ContainerName=clawbook
UserNS=keep-id:uid=1000,gid=1000
User=root
PublishPort=127.0.0.1:2222:22
PublishPort=127.0.0.1:3390:3389
PublishPort=127.0.0.1:4445:445
Volume=clawbook-home:/home/student
Volume=%h/source:/home/student/source

[Service]
Restart=always
TimeoutStartSec=900

[Install]
WantedBy=default.target
```

`%h` ist Ihr Home-Verzeichnis. Die Zeilen `UserNS`,
`User` und `Volume=%h/source…` weglassen, wenn Sie ohne
Ordner arbeiten; bei SELinux `:Z` an den Ordner anhängen.
`TimeoutStartSec=900` gibt dem ersten Start Zeit, das
Image zu laden.

Dann:

```bash
mkdir -p ~/source
systemctl --user daemon-reload
systemctl --user start clawbook
systemctl --user status clawbook
```

Beim ersten Start lädt podman das Image (mehrere
Gigabyte). `WantedBy=default.target` sorgt dafür, dass
systemd den Container mit Ihrer Benutzersitzung startet;
ein `enable` ist bei Quadlet nicht nötig. Dazu kommt
**Linger**: Mit Linger startet der Container schon beim
Hochfahren des Rechners und läuft nach dem Abmelden
weiter; ohne Linger startet er erst nach Ihrer Anmeldung
und endet mit dem Abmelden. Einmalig:

```bash
loginctl enable-linger "$USER"
```

Befehle für den Alltag mit Quadlet:

```bash
systemctl --user stop clawbook       # anhalten
systemctl --user start clawbook      # starten
systemctl --user restart clawbook    # neu anlegen (z.B. nach podman pull)
journalctl --user -u clawbook -e     # Meldungen
```

`podman ps`, `podman logs clawbook` und `podman exec`
funktionieren daneben wie gewohnt. In den Befehlen unten
steht `docker`; mit podman ersetzen Sie es durch `podman`.

## 4. Erster Start prüfen

```bash
docker ps
docker logs clawbook
```

Der erste Start („Kaltstart“) dauert bis zu drei Minuten;
der Container erzeugt dabei seine Schlüssel. **Warten Sie,
bis `docker logs clawbook` den Kasten mit den
Verbindungsdaten zeigt** — vorher gibt es den
SSH-Schlüssel noch nicht.
Der Kasten nennt den **privaten SSH-Schlüssel** und das
**Passwort der Dateifreigabe**. Er ist für Windows
formuliert (`mstsc`, `%USERPROFILE%`; die Zeile zur
Dateifreigabe nennt Port 445 und die IP einer
WSL-Distribution, wie sie für podman in WSL gilt); auf
diesem Weg gilt stattdessen: Bildschirm und SSH wie
unten, Samba unter `127.0.0.1:4445`.

Ob alles läuft, zeigt bei Docker `docker ps`: Nach dem
Kaltstart steht in der Spalte „STATUS“ `(healthy)` — das
Image prüft selbst, ob SSH, Bildschirm und Samba
antworten. Bei podman prüfen Sie mit
`podman healthcheck run clawbook` (keine Ausgabe und
Rückgabewert 0 heißt gesund) — oder einfach mit
`ssh clawbook` im nächsten Abschnitt.

## 5. SSH einrichten

Auf Ihrem Rechner:

```bash
mkdir -p ~/.ssh && chmod 700 ~/.ssh
docker exec clawbook cat /home/student/.ssh/id_ed25519 > ~/.ssh/clawbook
chmod 600 ~/.ssh/clawbook
```

Diesen Block an `~/.ssh/config` anhängen (Datei anlegen,
falls sie fehlt):

```text
Host clawbook
  HostName 127.0.0.1
  Port 2222
  User student
  IdentityFile ~/.ssh/clawbook
  IdentitiesOnly yes
```

Prüfen mit `ssh clawbook` — beim ersten Mal „Permanently
added …“. **Ab hier sind Sie im Container**, als `student`;
die Eingabeaufforderung zeigt `student@…:~$`.
Vorher fragt der Container beim ersten Mal nach der
GitHub-Anmeldung (siehe [GitHub](../setup/github.md));
danach öffnet sich das clawbook-Menü. Mit `0` kommen Sie
in die Eingabezeile, mit `clawbook` jederzeit zurück ins
Menü. Dort:

```bash
clawbook check
```

zeigt, ob alle Werkzeuge da sind (der ältere Befehl
`clawbook-check` tut dasselbe). `exit` bringt Sie
zurück auf Ihren Rechner.

## 6. VS Code, Bildschirm, Dateien

- **VS Code:** wie in der [Installation](../installation.md),
  Abschnitt 5 — Erweiterung „Remote - SSH“, „Connect to
  Host…“ → `clawbook`, Ordner `/home/student/source`.
  Haben Sie `~/source` eingebunden, können Sie den Ordner
  auch direkt lokal öffnen; Terminal und Werkzeuge haben
  Sie dann aber nur über die Remote-Verbindung.
- **Bildschirm:** Sie brauchen einen Remote-Desktop-Client,
  zum Beispiel **Remmina** (Protokoll RDP, Server
  `127.0.0.1:3390`) oder FreeRDP im Terminal:

  ```bash
  xfreerdp3 /v:127.0.0.1:3390 /cert:ignore
  ```

  (Paket `freerdp3-x11` bzw. `freerdp`; bei älteren
  Versionen heißt der Befehl `xfreerdp`.) `/cert:ignore`
  übergeht die Warnung vor dem selbst ausgestellten
  Zertifikat — vertretbar, weil die Verbindung Ihren
  Rechner nicht verlässt. Ein Passwort gibt es nicht.
  Oben in der Leiste: Chromium und ein Terminal, beide
  als `student`.

  **Nur auf einem Rechner, den Sie allein benutzen:** Der
  Bildschirm hat kein Passwort. Jeder, der sich an Ihrem
  Rechner anmelden kann, kommt damit in den Container —
  und dort gibt es passwortloses `sudo` und Ihre
  Anmeldungen. Auf einem Rechner mit mehreren Benutzern
  die Zeile `-p 127.0.0.1:3390:3389` weglassen.
- **Dateien:** Mit dem Ordner aus Abschnitt 1 liegen Ihre
  Projekte in `~/source` auf Ihrem Rechner. Die
  Samba-Freigabe (Port 4445) zeigt das ganze Home von
  `student`; Dateimanager wie GNOME „Dateien“ nehmen
  `smb://127.0.0.1:4445/student` (Benutzer `student`,
  Passwort aus dem Start-Kasten) — nicht getestet.
  Zuverlässiger geht es mit `mount.cifs` (Paket
  `cifs-utils`):

  ```bash
  mkdir -p ~/clawbook-home
  sudo mount -t cifs //127.0.0.1/student ~/clawbook-home \
    -o port=4445,vers=3.0,user=student,uid="$(id -u)",gid="$(id -g)"
  # später wieder aushängen:
  sudo umount ~/clawbook-home
  ```

## 7. Accounts und Werkzeuge einrichten

Wie jeder Account angelegt und jedes Werkzeug angemeldet
wird, steht im [Setup](../setup/README.md). Die Befehle
dort geben Sie **im Container** ein (nach `ssh clawbook`
oder im VS-Code-Terminal). Links aus dem Terminal öffnen
Sie im Browser Ihres Rechners; nur NotebookLM braucht den
Browser im Container über den Bildschirm.

## 8. Alltag und aktualisieren

Nach einem Neustart läuft der Container von selbst
(Docker: Neustart-Richtlinie; podman: Quadlet).

```bash
docker ps                 # läuft er?
docker stop clawbook      # anhalten (Docker; bleibt angehalten)
docker start clawbook     # wieder starten
docker logs clawbook      # Start-Kasten und Meldungen
```

Mit Quadlet nehmen Sie zum Anhalten und Starten
`systemctl --user stop|start clawbook`.

### Aktualisieren

Ein neues Image bringt neuere Werkzeuge. Sie entfernen den
Container und legen ihn mit demselben Volume neu an — das
Home bleibt, **wenn es im Volume liegt**. Deshalb vorher
prüfen und sichern:

1. **Sicherung schreiben** (Abschnitt 9). Immer.
2. **Prüfen, dass das Home im Volume liegt:**

   ```bash
   docker inspect clawbook --format '{{json .Mounts}}'
   ```

   In der Ausgabe muss `"Name":"clawbook-home"` mit
   `"Destination":"/home/student"` stehen. Fehlt das,
   liegt Ihr Home im Container — dann **nicht**
   entfernen, sondern erst mit `docker exec clawbook tar
   -C /home/student -cpf - . > home-rettung.tar` sichern.

3. **Docker:** neues Image ziehen, Container anhalten und
   entfernen, neu anlegen:

   ```bash
   docker pull ghcr.io/schlingensiepen/clawbook-lehre:latest
   docker stop clawbook
   docker rm clawbook
   ```

   Dann den `docker run`-Befehl aus Abschnitt 2 erneut
   ausführen. Danach optional `docker image prune` — das
   löscht alte, nicht mehr benutzte Image-Schichten.

   **podman mit Quadlet:** Quadlet legt den Container bei
   jedem Start neu aus dem Image an; es genügt:

   ```bash
   podman pull ghcr.io/schlingensiepen/clawbook-lehre:latest
   systemctl --user restart clawbook
   ```

Der SSH-Schlüssel bleibt derselbe. Was nicht bleibt:
Installationen außerhalb des Homes (siehe
[Pflege](../pflege.md), Abschnitt 3).

## 9. Sichern und mitnehmen

Ein `tar`-Archiv Ihres Homes im selben Format wie die
Sicherungen des Windows-Skripts (`home-<datum>.tar`) —
also auch dort importierbar. Ein Hilfscontainer (ein
kleines Debian) packt das Volume; er läuft als root,
deshalb übergibt er die Datei am Ende an Sie und macht
sie nur für Sie lesbar. Der Container muss dabei
angehalten sein.

```bash
ziel="$HOME/clawbook/sicherungen"
mkdir -p "$ziel" && chmod 700 "$ziel"
datei="home-$(date +%Y-%m-%d-%H%M).tar"
docker stop clawbook
docker run --rm -v clawbook-home:/h -v "$ziel:/out" \
  docker.io/library/debian:trixie-slim \
  sh -c "tar -C /h -cpf /out/$datei . && chown $(id -u):$(id -g) /out/$datei && chmod 600 /out/$datei"
docker start clawbook
```

Bei rootless podman gehört die Datei ohnehin Ihnen; das
`chown` schadet nicht.

**Mit Quadlet** nehmen Sie statt `docker stop clawbook`
und `docker start clawbook` die Befehle
`systemctl --user stop clawbook` und
`systemctl --user start clawbook`. Ein `podman stop`
genügt dort nicht: systemd startet den Container wegen
`Restart=always` gleich wieder, und die Sicherung liefe
bei laufendem Container.

**Das Archiv enthält Ihre Anmeldungen und Ihren privaten
SSH-Schlüssel** — behandeln Sie es wie ein Passwort. Legen
Sie den Ordner **nicht** in einen Cloud-Ordner (Nextcloud,
Dropbox, OneDrive, iCloud); ein Umzug per USB-Stick oder
verschlüsseltem Speicher ist der richtige Weg.

Haben Sie `~/source` als Ordner eingebunden, ist er im
Archiv **nicht** enthalten (er liegt nicht im Volume) —
sichern Sie ihn getrennt, etwa mit `tar` oder Ihrem
üblichen Backup. Beim Import auf einem Windows-Rechner
landet er dann nicht automatisch in `~/source`.

### Importieren

Leeres Volume, Archiv entpacken, Container anlegen.
Existiert schon ein Volume, vorher sichern (oben), dann
Container und Volume entfernen — **`docker volume rm`
ist unwiderruflich**, danach ist das alte Home weg:

```bash
docker stop clawbook && docker rm clawbook   # Quadlet: nur systemctl --user stop clawbook
docker volume rm clawbook-home
```

Dann importieren — `<ihre-datei>.tar` durch den Namen
Ihrer Sicherung ersetzen:

```bash
ziel="$HOME/clawbook/sicherungen"
docker volume create clawbook-home
docker run --rm -v clawbook-home:/h -v "$ziel:/in" \
  docker.io/library/debian:trixie-slim \
  tar -C /h -xpf /in/<ihre-datei>.tar
```

Mit rootless podman gehören die entpackten Dateien danach
`student` nur, wenn Sie beim Import dieselbe
`--userns`-Einstellung nehmen wie beim Container
(`podman run --rm --userns=keep-id:uid=1000,gid=1000 …`).
Dann Container anlegen (Abschnitt 2 bzw. 3) und SSH
(Abschnitt 5) wiederholen. Meldet SSH „REMOTE HOST
IDENTIFICATION HAS CHANGED“:

```bash
ssh-keygen -R "[127.0.0.1]:2222"
```

## Wenn etwas nicht geht

- **„permission denied“ beim Aufruf von `docker`** — Sie
  sind nicht in der Gruppe `docker`, oder die
  Mitgliedschaft gilt noch nicht: `newgrp docker` oder
  neu anmelden.
- **`student` darf nicht in `~/source` schreiben** —
  Benutzernummern passen nicht (Abschnitt 1); bei podman
  fehlt `--userns=keep-id…`; bei SELinux fehlt `:Z`.
- **podman: Container stoppt sofort, Log meldet
  Rechtefehler** — fehlt `--user root` bzw. `User=root`
  neben `keep-id`? Ohne das startet der Prozess-Verwalter
  nicht als root.
- **Quadlet: `systemctl --user start clawbook` meldet
  „Unit clawbook.service not found“** — Datei liegt nicht
  unter `~/.config/containers/systemd/` oder endet nicht
  auf `.container`; nach Änderungen `daemon-reload`.
  Fehler in der Datei zeigt
  `/usr/lib/systemd/system-generators/podman-system-generator --user --dryrun`.
- **Container läuft nach Neustart nicht** (podman) —
  `loginctl enable-linger` gesetzt? `systemctl --user
  status clawbook` und `journalctl --user -u clawbook`
  zeigen, was passiert ist.
- **„port is already allocated“** — Port belegt; andere
  Ports nehmen und `-e CLAWBOOK_SSH_PORT=…` bzw.
  `-e CLAWBOOK_RDP_PORT=…` (Quadlet: `Environment=…`)
  mitgeben, damit der Start-Kasten stimmt; SSH-Config
  anpassen.
- **`ssh clawbook`: „Connection refused“** — Container
  läuft nicht oder ist im Kaltstart: `docker ps`.
- **`ssh clawbook` fragt nach einem Passwort** — Schlüssel
  fehlt, ist unvollständig (zu früh kopiert, vor dem
  Kasten im Log) oder hat nicht Rechte `600`: Abschnitt 5
  wiederholen.
- **`docker ps` zeigt `(unhealthy)`** — ein Dienst im
  Container antwortet nicht; `docker logs clawbook` lesen.
  Haben Sie Samba mit `-e CLAWBOOK_SAMBA=0` abgeschaltet,
  läuft der Dienst nicht und wird auch nicht geprüft; das
  ist nicht die Ursache.

Kommen Sie nicht weiter, wenden Sie sich an die Betreuung
Ihrer Lehrveranstaltung. Nutzen Sie clawbook außerhalb
einer Lehrveranstaltung, öffnen Sie ein Issue im
GitHub-Repository des Projekts
(`schlingensiepen/clawbook-lehre`).
