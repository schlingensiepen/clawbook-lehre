# OpenAI: Codex

Stand: 2026-12-23

> Die Anbieter ändern ihre Seiten, Menüs und Angebote
> laufend. Sieht etwas anders aus als hier beschrieben,
> suchen Sie den aktuellen Weg bitte selbst auf der
> Seite des Anbieters.

**Codex** (`codex`) ist der Coding-Agent von OpenAI im
Terminal. Er arbeitet wie Claude Code im Ordner, in
dem Sie ihn starten, mit den Modellen von OpenAI. Er
eignet sich als zweite Meinung: ein anderes Modell, das
Code prüft oder eine Aufgabe parallel bearbeitet. Sie
brauchen ihn nicht zwingend, aber er ist leicht
eingerichtet und mit dem kostenlosen ChatGPT-Plan
nutzbar.

**Kosten:** Codex läuft über Ihr **ChatGPT-Konto**.
Laut OpenAI enthalten alle ChatGPT-Pläne ein
Codex-Kontingent, auch der kostenlose Plan in kleinem
Umfang; mehr gibt es mit Go (8 US-Dollar im Monat),
Plus (20 US-Dollar) und Pro (ab 100 US-Dollar)
(Quelle: <https://learn.chatgpt.com/docs/pricing>,
Stand 2026-10-05). Alternativ zahlen Sie mit einem
API-Schlüssel pro Token. Ein dauerhaftes
Studierenden-Angebot für Deutschland konnten wir zum
Stand nicht belegen; OpenAI hat in der Vergangenheit
zeitlich begrenzte Aktionen für Studierende angeboten
— prüfen Sie <https://openai.com/chatgpt/pricing/> und
fragen Sie die Betreuung Ihrer Lehrveranstaltung, ob
Ihre Hochschule ChatGPT Edu hat.

## Beim Anbieter

**Das tun Sie selbst** — das lässt sich nicht
automatisieren.

### Weg 1: ChatGPT-Konto

1. Auf <https://chatgpt.com> ein Konto anlegen oder
   das bestehende nutzen.
2. Zum Ausprobieren reicht der kostenlose Plan. Wenn
   das Kontingent nicht reicht, unter „Upgrade“ einen
   Plan wählen. **Abos verlängern sich monatlich
   automatisch**; kündigen unter Settings →
   Subscription, Datum in den Kalender.

### Weg 2: API-Schlüssel

1. Auf <https://platform.openai.com> ein Konto
   anlegen, unter „Billing“ Guthaben aufladen.
   Automatisches Nachladen („auto recharge“)
   ausschalten und unter „Limits“ ein monatliches
   Ausgabenlimit setzen.
2. Unter „API keys“ einen Schlüssel erzeugen und
   sofort kopieren — er wird nur einmal angezeigt.

Abgerechnet wird dann pro Token zu den API-Preisen,
unabhängig von Ihrem ChatGPT-Plan.

## Im clawbook

**Das erledigt clawbook:** Codex (`codex`) ist
installiert, und die
[Agenten-Ausstattung](../agenten-ausstattung.md) trägt
MCP-Server, Skills und Hinweise zu den Werkzeugen ein.

**Das tun Sie selbst:** anmelden und starten. Der Zugang
gehört zu Ihrem Konto; das lässt sich nicht
automatisieren.

### Weg 1: mit dem ChatGPT-Konto anmelden

Weil im Container kein Browser läuft, nutzen Sie die
Anmeldung per Gerätecode:

```bash
codex login --device-auth
```

Codex zeigt einen Link und einen Code. Öffnen Sie den
Link im Browser unter Windows, melden Sie sich bei
ChatGPT an und geben Sie den Code ein (siehe
[Übersicht](README.md), „So klappt die Anmeldung im
Browser“). Codex meldet im Terminal, dass die
Anmeldung geklappt hat. Der Zugang liegt danach in
`~/.codex/auth.json` — behandeln Sie die Datei wie ein
Passwort; Codex erneuert die Anmeldung von selbst.

### Weg 2: mit API-Schlüssel anmelden

Den Schlüssel geben Sie nicht im Befehl ein, sondern
unsichtbar über `read -rs` (Muster in der
[Übersicht](README.md), Regel 2):

```bash
read -rs KEY
echo "$KEY" | codex login --with-api-key
unset KEY
```

Nach der ersten Zeile den Schlüssel einfügen und Enter
drücken; es erscheint nichts, das ist richtig. Tragen
Sie den Schlüssel **nicht** in `~/.bashrc` ein.

### Starten

Codex liest und ändert Dateien in dem Ordner, in dem
Sie es starten, und führt dort Befehle aus. Deshalb
immer in einen Projektordner wechseln:

```bash
cd ~/source/<Bereich>/<Projekt>
codex                              # interaktiv
codex "Beschreibe dieses Projekt"  # eine Aufgabe, dann Ende
```

Beim ersten Start in einem Ordner fragt Codex, ob Sie
dem Ordner vertrauen — für Ihren eigenen
Projektordner: ja. Verlassen mit `/exit`.

## Prüfen

```bash
codex login status
```

zeigt, ob und womit Sie angemeldet sind („Logged in
using ChatGPT“ oder „using API key“).

```bash
codex doctor
```

prüft Anmeldung, Netzwerk und Sandbox in einem
Durchgang.

## Typische Fehler

- **`codex login` ohne `--device-auth` bleibt hängen
  oder meldet, dass der Browser nicht geöffnet werden
  kann** → Im Container gibt es keinen Browser. Immer
  `codex login --device-auth` verwenden.
- **„Usage limit reached“** oder ähnliche Meldung →
  Das Kontingent Ihres ChatGPT-Plans ist für diesen
  Zeitraum verbraucht. Warten, bis es sich erneuert,
  oder den Plan erhöhen. Mit API-Schlüssel gibt es
  kein Kontingent, aber jede Anfrage kostet.
- **Codex nutzt den API-Schlüssel, obwohl Sie sich mit
  ChatGPT angemeldet haben** → Eine Umgebungsvariable
  `OPENAI_API_KEY` ist gesetzt. Prüfen mit
  `env | grep OPENAI`, Eintrag aus `~/.bashrc`
  entfernen, neu verbinden.
- **Anmeldung verloren nach neuem Home-Volume** →
  `~/.codex/` liegt im Home-Verzeichnis. Mit neuem
  Volume einfach `codex login --device-auth`
  wiederholen.
- **Konto wechseln** → `codex logout`, dann neu
  anmelden.

## Wenn etwas nicht geht

Erst „Typische Fehler“ oben, dann `codex doctor`.
Bleibt es beim Fehler: Wenden Sie sich an die Betreuung
Ihrer Lehrveranstaltung, mit der Ausgabe von
`codex doctor` und der Fehlermeldung — ohne
Gerätecode und ohne `~/.codex/auth.json`. Fragen zu
Kontingent und Abo klärt nur OpenAI
(<https://help.openai.com>).
