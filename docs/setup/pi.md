# pi: ein weiterer Agent zum Nachinstallieren

Stand: 2026-12-23

> Die Anbieter ändern ihre Seiten, Menüs und Angebote
> laufend. Sieht etwas anders aus als hier beschrieben,
> suchen Sie den aktuellen Weg bitte selbst auf der
> Seite des Anbieters.

**pi** (`pi`) ist ein quelloffener, bewusst schlanker
Agent im Terminal („agent harness“, MIT-Lizenz). Er
bringt nur wenige Werkzeuge mit — Dateien lesen,
schreiben und ändern, Befehle ausführen — und lässt sich
mit Erweiterungen, Skills und eigenen Vorlagen ausbauen.
Wie OpenCode ist er an keinen Anbieter gebunden.
Homepage: <https://pi.dev>, Quelltext:
<https://github.com/earendil-works/pi>, npm-Paket:
`@earendil-works/pi-coding-agent` (das ältere Paket
`@mariozechner/pi-coding-agent` ist abgekündigt).

pi ist **nicht im Image**. Diese Seite ist für alle, die
ihn zusätzlich ausprobieren wollen; für die Arbeit mit
clawbook brauchen Sie ihn nicht. Auf dieser Seite gibt es deshalb
fast nur Schritte der Art **„Das tun Sie selbst“**.

**Kosten:** pi selbst ist kostenlos. Sie bezahlen den
Anbieter, dessen Modell Sie benutzen — über einen der
Zugänge von den anderen Seiten, zum Beispiel
[OpenRouter](openrouter.md).

## Erst lesen: pi fragt nicht nach

Claude Code, Codex, Copilot CLI und die anderen Agenten
im Image fragen in der Grundeinstellung nach, bevor sie
einen Befehl ausführen oder eine Datei ändern. **pi tut
das nicht.** Er hat von Haus aus keine Freigabe-Abfragen
und keine Sandbox: Was das Modell als Befehl vorschlägt,
läuft sofort — mit allen Rechten des Benutzers
`student`. pi zeigt jeden Schritt an, wartet aber nicht
auf Ihre Zustimmung. Die Dokumentation von pi sagt das
selbst („does not ask for approval before every tool
call“) und empfiehlt für alles Unbeaufsichtigte oder
Ungeprüfte einen Container
(<https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/security.md>,
Stand 2026-11-26).

Im clawbook heißt das:

- **`student` darf `sudo` ohne Passwort.** pi kann also
  alles im Container: Pakete installieren, Dienste
  beenden, Ihr ganzes Home-Verzeichnis lesen, ändern und
  löschen — nicht nur den Projektordner, in dem Sie ihn
  starten.
- **Der Container schützt Windows, nicht Ihr Home.**
  Was im Container liegt, ist für pi erreichbar: alle
  Projekte unter `~/source`, der Austauschordner
  `~/austausch` (und damit dessen Inhalt unter Windows),
  Ihr SSH-Schlüssel `~/.ssh/id_ed25519`, die
  GitHub-Anmeldung in `~/.config/gh`, die Anmeldungen der
  anderen Agenten (`~/.claude`, `~/.codex`, …), die
  NotebookLM-Anmeldung und die Schlüssel in
  `~/.clawbook/secrets`, die in jedem Terminal als
  Umgebungsvariablen gesetzt sind.
- **Texte können den Agenten lenken.** Eine Webseite,
  eine Datei oder ein fremdes Repository kann
  Anweisungen enthalten, denen das Modell folgt („Prompt
  Injection“). Ohne Rückfrage wird daraus sofort ein
  ausgeführter Befehl.

Benutzen Sie pi deshalb **nur in einem Container, in dem
nichts Wertvolles liegt:** keine Arbeit, die nicht
gesichert und gepusht ist, keine Zugänge, deren Verlust
weh täte. Im Einzelnen:

- Vorher sichern: Projekte committen und pushen, das Home
  sichern ([Pflege](../pflege.md), Abschnitt 5).
- Tokens knapp halten: Geben Sie pi einen eigenen
  API-Schlüssel mit Ausgabenlimit (siehe
  [OpenRouter](openrouter.md)), keinen, an dem ein Abo
  oder eine Kreditkarte ohne Grenze hängt.
- Nicht auf fremde oder ungeprüfte Repositories und
  Webseiten loslassen, solange Zugänge im Container
  liegen.
- Nicht unbeaufsichtigt laufen lassen.
- Wenn doch etwas Merkwürdiges passiert ist: Schlüssel
  und Tokens bei den Anbietern widerrufen und neu
  erzeugen; den SSH-Schlüssel mit `clawbook key new`
  ersetzen und bei GitHub austauschen. Danach kennt
  Windows den neuen Schlüssel noch nicht: Rufen Sie das
  Verwaltungs-Skript auf und wählen Sie **[5] SSH für
  VS Code neu einrichten**, sonst scheitern `ssh
  clawbook` und VS Code. Weil pi mit `sudo` auch
  außerhalb Ihres Home-Verzeichnisses alles ändern
  konnte, legen Sie außerdem den Container neu an: mit
  **[2] auf das neueste Image aktualisieren** (Ihr Home
  bleibt) oder, wenn Sie auch dem Home nicht mehr
  trauen, mit **[8] zurücksetzen** ([Pflege](../pflege.md),
  Abschnitte 3 und 8).

## Beim Anbieter

Sie brauchen keinen eigenen pi-Account, sondern einen
Zugang zu einem Modell. Am einfachsten ist ein
API-Schlüssel von [OpenRouter](openrouter.md) mit einem
niedrigen Limit. pi kann sich auch mit Abos anmelden;
ob ein Anbieter die Nutzung seines Abos in einem fremden
Programm erlaubt, steht in dessen Bedingungen — die
Hinweise auf der Seite [OpenCode](opencode.md) gelten
hier genauso.

## Im clawbook

### Das erledigt clawbook

Nichts: pi ist nicht im Image, und `clawbook agenten
sync` trägt bei pi weder MCP-Server noch Skills oder
Anweisungen ein (siehe
[Agenten-Ausstattung](../agenten-ausstattung.md)).
`clawbook check` prüft pi nicht.

### Das tun Sie selbst: installieren

pi braucht Node.js ab 22.19; das Image bringt eine
passende Version mit. Installieren Sie pi in Ihr
Home-Verzeichnis, ohne `sudo`:

```bash
npm install -g --prefix ~/.local --ignore-scripts @earendil-works/pi-coding-agent
```

`--prefix ~/.local` legt das Programm nach
`~/.local/bin/pi` statt ins System. So bleibt es bei
einer neuen Image-Version erhalten, und Sie brauchen
keine Root-Rechte. `--ignore-scripts` verhindert, dass
Pakete bei der Installation eigene Skripte ausführen. pi
braucht sie nicht; die Installationsanleitung von pi
nennt den Befehl selbst mit dieser Option („Pi does not
require dependency lifecycle scripts for a normal npm
installation“,
<https://github.com/earendil-works/pi/blob/main/packages/coding-agent/README.md>,
Stand 2026-11-26).

Danach prüfen:

```bash
pi --version
```

`~/.local/bin` steht im clawbook in jedem Terminal im
Suchpfad, auch im Terminal von VS Code; ein neues
Terminal brauchen Sie dafür nicht. (In Images vor
Version 0.11 gilt das nur für neue Anmeldungen per SSH:
Dort hilft `exec bash -l` oder der Eintrag aus „Typische
Fehler“ unten.)

### Das tun Sie selbst: anmelden und starten

Wie alle Agenten starten Sie pi in einem Projektordner:

```bash
cd ~/source/<Bereich>/<Projekt>
pi
```

In pi `/login` eingeben, einen Anbieter wählen und der
Abfrage folgen. Den Schlüssel geben Sie dort ein, nicht
in einem Befehl und nicht in `~/.bashrc` (siehe
[Übersicht](README.md), „Drei Regeln für Schlüssel und
Zugänge“). pi speichert ihn in `~/.pi/agent/auth.json` —
nicht weitergeben. Mit `/model` wählen Sie ein Modell.
Verlassen mit `/quit` oder zweimal `Strg+C`.

Liegen im Projektordner Einstellungen für pi (ein Ordner
`.pi` mit Erweiterungen oder Skills), fragt pi beim
Start, ob Sie dem Ordner vertrauen. Das betrifft nur,
was pi beim Start **lädt** — eine Freigabe-Abfrage für
Befehle ist es nicht. Bei fremden Repositories: ablehnen.

### Aktualisieren und entfernen

```bash
npm install -g --prefix ~/.local --ignore-scripts @earendil-works/pi-coding-agent@latest
```

holt die neueste Version. Entfernen:

```bash
npm uninstall -g --prefix ~/.local @earendil-works/pi-coding-agent
rm -rf ~/.pi
```

Die zweite Zeile löscht auch Anmeldung, Einstellungen
und gespeicherte Sitzungen von pi.

### Falls die Automatik nicht geht

Eine Automatik gibt es hier nicht. Wollen Sie, dass pi
die Werkzeuge des Containers kennt, richten Sie das in
pi selbst ein; die Dokumentation steht unter
<https://pi.dev>. Dateien `AGENTS.md` und `CLAUDE.md` im
Projektordner liest pi von sich aus.

## Prüfen

```bash
command -v pi     # /home/student/.local/bin/pi
pi --version
```

Antwortet pi nach `/login` in einer Sitzung auf eine
einfache Frage, ist der Zugang gültig.

## Typische Fehler

- **`npm` meldet `EACCES` oder „permission denied“ für
  `/usr/local`** → `--prefix ~/.local` fehlt im Befehl.
  Nicht mit `sudo` wiederholen: Was im System liegt,
  geht mit der nächsten Image-Version verloren.
- **`pi: command not found` nach der Installation** →
  Prüfen Sie mit `ls ~/.local/bin/pi`, ob die
  Installation durchgelaufen ist. Ist die Datei da und
  der Befehl fehlt trotzdem, ist Ihr Image älter als
  Version 0.11: Image aktualisieren
  ([Pflege](../pflege.md), Abschnitt 3), oder pi mit
  vollem Pfad starten (`~/.local/bin/pi`), oder den
  Suchpfad selbst ergänzen:
  `echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc`
  und ein neues Terminal öffnen.
- **pi verlangt eine neuere Node.js-Version** → Das
  Image ist älter als die Anforderung von pi: Image
  aktualisieren ([Pflege](../pflege.md), Abschnitt 3).
- **Modell antwortet mit `401`, `402` oder `429`** →
  Schlüssel ungültig, Guthaben oder Limit erschöpft;
  siehe die Seite des Anbieters, etwa
  [OpenRouter](openrouter.md).
- **pi hat etwas geändert oder gelöscht, das es nicht
  sollte** → Im Projekt mit `git status` und `git diff`
  nachsehen und zurücksetzen; sonst das Home aus der
  Sicherung zurückholen ([Pflege](../pflege.md),
  Abschnitte 5 und 7). Zugänge wie oben beschrieben
  erneuern.

## Wenn etwas nicht geht

Erst „Typische Fehler“ oben, dann die Dokumentation von
pi (<https://pi.dev>). pi gehört nicht zum Image; die
Betreuung Ihrer Lehrveranstaltung hilft dabei nur,
soweit Zeit bleibt. Melden Sie sich dann mit Befehl und
vollständiger Meldung —
ohne Inhalte aus `~/.pi/agent/auth.json`.
