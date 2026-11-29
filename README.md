# clawbook-lehre

Stand: 2026-11-29

Ein Container-Image eines fertig eingerichteten
Arbeitsrechners für die Arbeit mit KI-Agenten — und eine
Anleitung für Studierende, wie man ihn unter Windows ohne
Administrator-Rechte startet, pflegt und mitnimmt.

Das Projekt ist noch im Aufbau: Befehle, Menüs und
Anleitungen können sich noch ändern; die Anleitungen gelten
zum oben genannten Stand.

## Schnellstart unter Windows

PowerShell öffnen (kein Administrator nötig), diesen Befehl
einfügen (Rechtsklick) und mit Enter ausführen:

```powershell
irm https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/main/get-clawbook.ps1 | iex
```

Der Befehl lädt das aktuelle Verwaltungs-Skript und zeigt
ein Menü: beim ersten Mal „neu einrichten", danach
„starten", „aktualisieren", „mitnehmen" und mehr.
Voraussetzung ist WSL ab Version 3.0.1 (`wsl --version`
zeigt sie, `wsl --update` aktualisiert ohne
Administrator-Rechte). Was dann passiert und wie Sie sich
verbinden, steht in der [Installation](docs/installation.md).

> **Studieren Sie an der TH Ingolstadt?** In den CIP-Pools
> sind WSL und WSLC bereits installiert. Wollen Sie
> clawbook woanders nutzen, folgen Sie den Hinweisen zur
> [Installation zu Hause](docs/installation.md#wsl-zu-hause-installieren).

> **An einem Poolrechner?** In vielen Pools wird Ihr
> Windows-Profil beim Abmelden gelöscht, und das
> Netzlaufwerk ist für eine Sicherung oft zu klein.
> Nehmen Sie Ihren Stand deshalb vor jedem Abmelden auf
> einem USB-Stick mit:
> [Pflege, Abschnitt 9](docs/pflege.md#9-auf-hochschul--und-poolrechnern).

## Anleitungen

- [Wegweiser](docs/README.md) — was clawbook ist, in
  welcher Reihenfolge Sie die Anleitungen lesen, und die
  wichtigsten Begriffe
- [Installation](docs/installation.md) — Voraussetzungen,
  der eine Befehl, verbinden mit Terminal, VS Code und
  Bildschirm
- [Setup](docs/setup/README.md) — Accounts je Anbieter
  anlegen und die Werkzeuge im Container anmelden
- [Agenten-Ausstattung](docs/agenten-ausstattung.md) —
  MCP-Server, Skills und Hinweise kommen bei allen
  Agenten an; Schlüssel für Stitch und Wiki.js setzen
- [Kurse und Technikpakete](docs/kurse-und-pakete.md) —
  Werkzeuge für eine Lehrveranstaltung hinzufügen
  (Java, .NET, Datenbanken, ESP32 …) und je Kurs ein
  eigenes VS Code einrichten
- [Pflege](docs/pflege.md) — täglich starten,
  aktualisieren, sichern, auf einen anderen Rechner
  umziehen
- [Eigener Rechner](docs/privat/README.md) — clawbook
  dauerhaft mit Docker oder podman unter Windows, macOS
  oder Linux (vom Projekt nicht getestet)

Bei Problemen hilft der Abschnitt „Wenn etwas nicht geht"
am Ende jeder Anleitung — und sonst die Betreuung Ihrer
Lehrveranstaltung.

## Neu in Version 0.11

- **Sicherung direkt auf den USB-Stick:** Menüpunkt [3]
  fragt, wohin die Sicherung soll, und bietet
  angesteckte Wechsellaufwerke an; danach räumt er auf
  Wunsch alte Sicherungen weg
  ([Pflege](docs/pflege.md), Abschnitte 5 und 9).
- **Mehrere clawbooks auf einem Rechner („Bücher“):**
  Menüpunkte [13] und [14]. Ihr bisheriges clawbook ist
  das Buch `standard`; Austauschordner und Sicherungen
  liegen deshalb jetzt unter
  `%USERPROFILE%\clawbook\standard\`. Das Skript bietet
  den Umzug beim ersten Start an
  ([Pflege](docs/pflege.md), Abschnitt 11).
- **Technikpakete, die sich aktuell halten:** `clawbook`
  fragt beim Öffnen des Menüs, wenn es für ein solches
  Paket eine neue Version gibt; nachholen mit
  `clawbook pakete aktualisieren`
  ([Kurse und Technikpakete](docs/kurse-und-pakete.md#neue-versionen-beim-start)).
- **Im Container:** `~/.local/bin` steht in jedem
  Terminal im Suchpfad; der Container trägt seinen Namen
  als Rechnernamen (`student@clawbook`); Node.js, `uv`,
  `gh` und die Agenten-Werkzeuge sind auf neuerem Stand.
- **Meldungen in der Sie-Form:** Verwaltungs-Skript und
  `clawbook` sprechen Sie jetzt durchgehend mit „Sie“
  an, ebenso alle Anleitungen.
- **tmux-helper:** Das Skript lädt eine feste Fassung
  und prüft sie gegen eine Prüfsumme, die im Skript
  selbst steht.

## Empfehlung: tmux-helper

Agenten laufen im Container gern lange in
tmux-Sitzungen. [tmux-helper](https://github.com/schlingensiepen/tmux-helper)
öffnet diese Sitzungen unter Windows als Tabs im Windows
Terminal und verbindet sie per SSH — auch mit
`clawbook`. Er ist ein eigenes Projekt und gehört nicht
zum Image; das Verwaltungs-Skript lädt und startet ihn
über Menüpunkt **[12]** (braucht Windows Terminal, siehe
[Installation](docs/installation.md), Abschnitt 4).

## Was entsteht hier?

Ein vorbereiteter Arbeitsrechner als Container: die
üblichen Entwicklungswerkzeuge, mehrere KI-Agenten-Werkzeuge
mit ihren Anbindungen, ein grafischer Zugang per
Remotedesktop und ein Verwaltungs-Skript für Windows, das
Start, Aktualisierung und Sicherung übernimmt. Wer damit
arbeiten will, soll nicht jedes Werkzeug einzeln einrichten
müssen, sondern ein erprobtes Setup auf einmal bekommen.

Das Image wird über GitHub Actions gebaut und unter
`ghcr.io/schlingensiepen/clawbook-lehre` veröffentlicht.

## Für Entwickler

Dieser Teil ist für alle, die am Image oder am Skript
mitarbeiten; Studierende brauchen ihn nicht.

### Aufbau des Repositorys

- `get-clawbook.ps1` — der Einstieg: lädt das
  Verwaltungs-Skript nach `%LOCALAPPDATA%\clawbook` und
  startet es
- `windows/clawbook.ps1` — das Verwaltungs-Skript: Menü
  und Aktionen (starten, aktualisieren, mitnehmen,
  importieren, SSH einrichten, Status, anhalten,
  zurücksetzen) über WSLC, dazu die VSCodePacks (je Kurs
  eines) und der Aufruf des Kurs-Menüs im Container
- `deploy/Containerfile` — Bauanleitung des Images
- `deploy/versions.env` — festgelegte Versionen aller
  Werkzeuge, für `uv` und `gh` mit Prüfsumme (SHA-256) des
  Downloads; ein wöchentlicher Workflow meldet neuere
  und nennt dazu die neue Prüfsumme
- `deploy/rootfs/` — Dateien, die ins Image kopiert
  werden: Start-Schritt (`etc/cont-init.d`), Dienste
  SSH, Bildschirm (Weston-RDP) und Samba
  (`etc/services.d`, gestartet von s6-overlay),
  Befehl `clawbook` (Menü, GitHub-Anmeldung, Prüfung,
  Kurse und Technikpakete, Wiederherstellung nach einem
  neuen Image, Agenten-Ausstattung; `clawbook-check` als
  kurzer Aufruf), Einträge der Agenten-Ausstattung
  (`usr/share/clawbook/agenten.d`, Format in
  [Agenten-Ausstattung](docs/agenten-ausstattung.md)),
  Paketquelle und Paket-Cache im Home (`etc/apt`),
  Voreinstellungen
- `deploy/smoke-test.sh`, `deploy/check-versions.sh` —
  Rauchtest des gebauten Images und Versions-Bericht
- `.github/workflows/` — Bau mit Lint und Rauchtest,
  Veröffentlichung, wöchentlicher Versions-Bericht
- `docs/` — die Anleitungen; der Anhang der
  [Installation](docs/installation.md) beschreibt einen
  Ausweichweg mit podman in einer WSL-Distribution

### Paket-Repository clawbook-apt

Kurse und Technikpakete sind Debian-Pakete und liegen
nicht in diesem Repository, sondern im signierten
apt-Repository
[clawbook-apt](https://github.com/schlingensiepen/clawbook-apt)
(veröffentlicht unter
<https://schlingensiepen.github.io/clawbook-apt/>). Das
Image kennt die Quelle und vertraut nur ihrem Schlüssel
(`deploy/rootfs/etc/apt/sources.list.d/clawbook.sources`,
`deploy/rootfs/usr/share/keyrings/`). Ein neuer Kurs oder
ein neues Technikpaket entsteht dort per Pull Request;
wie, beschreibt die README von clawbook-apt.

### Selbst bauen

Mit podman:

```bash
podman build -f deploy/Containerfile \
  $(grep -v '^#' deploy/versions.env | grep . | sed 's/^/--build-arg /') \
  -t clawbook-lehre .
```

## Lizenz

© 2026 Jörn Schlingensiepen

- Quelltext (Container-Definition, Skripte,
  Workflows): [Apache License 2.0](LICENSE)
- Dokumentation: [Creative Commons Namensnennung 4.0
  International (CC BY 4.0)](LICENSE-docs)

Namensnennung bei Weiterverwendung der Dokumentation:
„Jörn Schlingensiepen, clawbook-lehre, CC BY 4.0".
