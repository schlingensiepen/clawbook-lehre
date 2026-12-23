# OpenCode mit verschiedenen Anbietern

Stand: 2026-12-23

> Die Anbieter ändern ihre Seiten, Menüs und Angebote
> laufend. Sieht etwas anders aus als hier beschrieben,
> suchen Sie den aktuellen Weg bitte selbst auf der
> Seite des Anbieters.

**OpenCode** (`opencode`) ist ein quelloffener
Coding-Agent im Terminal. Sein Unterschied zu Claude
Code, Codex und Copilot: Er ist an keinen Anbieter
gebunden. Sie melden einen oder mehrere Anbieter an
und wechseln in der Sitzung zwischen deren Modellen.
Das macht ihn zum Werkzeug für Vergleiche: dieselbe
Aufgabe mit verschiedenen Modellen.

**Kosten:** OpenCode selbst ist kostenlos. Sie
bezahlen den Anbieter, dessen Modell Sie benutzen —
über einen der Zugänge, die Sie auf den anderen Seiten
einrichten. Der einfachste Einstieg ist
[OpenRouter](openrouter.md): ein Schlüssel, viele
Modelle, einige davon kostenlos.

## Beim Anbieter

**Das tun Sie selbst** — das lässt sich nicht
automatisieren.

Sie brauchen keinen eigenen OpenCode-Account, sondern
mindestens einen dieser Zugänge:

| Anbieter in OpenCode | Was Sie brauchen | Seite |
|---|---|---|
| OpenRouter | API-Schlüssel | [OpenRouter](openrouter.md) |
| OpenAI | ChatGPT Plus oder Pro, oder API-Schlüssel | [OpenAI](openai.md) |
| Anthropic | nur API-Schlüssel aus der Claude Console | [Anthropic](anthropic.md) |
| GitHub Copilot | GitHub-Konto mit Copilot-Plan | [GitHub](github.md) |

Was die Anbieter erlauben (Stand 2026-10-05):

- **OpenAI** erlaubt ausdrücklich, das
  ChatGPT-Kontingent in Partnerprogrammen zu nutzen
  („Sign in with ChatGPT"); OpenCode ist Partner. Das
  gilt nur für Plus und Pro, nicht für den kostenlosen
  Plan, und Sie können in ChatGPT unter Settings →
  Usage je App ein Wochenlimit setzen (Quelle:
  <https://help.openai.com/en/articles/20001542-using-your-chatgpt-plan-in-other-apps-and-sites>).
- **Anthropic verbietet** die Nutzung eines
  Claude-Pro/Max-Abos in Fremdprogrammen; OpenCode hat
  diesen Anmeldeweg entfernt und schreibt in seiner
  Doku: „Anthropic explicitly prohibits this"
  (<https://opencode.ai/docs/providers/>). Für
  Anthropic-Modelle in OpenCode brauchen Sie also einen
  API-Schlüssel mit Guthaben aus der Claude Console —
  oder Sie nehmen sie über OpenRouter.
- **GitHub** schließt im kostenlosen Studierenden-Plan
  „Drittanbieter-Agenten" aus
  (<https://docs.github.com/en/copilot/get-started/plans>).
  Ob OpenCode über Ihren Copilot-Zugang Modelle
  bekommt, probieren Sie am besten aus; die Copilot CLI
  selbst funktioniert mit dem Plan auf jeden Fall.

## Im clawbook

**Das erledigt clawbook:** OpenCode (`opencode`) ist
installiert, und die
[Agenten-Ausstattung](../agenten-ausstattung.md) trägt
MCP-Server, Skills und Hinweise zu den Werkzeugen ein.

**Das tun Sie selbst:** anmelden und starten. Der Zugang
gehört zu Ihrem Konto; das lässt sich nicht
automatisieren.

### Anbieter anmelden

```bash
opencode auth login
```

OpenCode zeigt eine Liste der Anbieter; mit den
Pfeiltasten auswählen oder den Namen tippen. Schlüssel
geben Sie in der Abfrage des Programms ein, nicht im
Befehl — so landen sie nicht in der Historie. Dann je
nach Anbieter:

- **OpenRouter:** Schlüssel einfügen, Enter.
- **OpenAI:** „ChatGPT Plus/Pro" wählen; OpenCode
  zeigt einen Link für die Anmeldung im Browser unter
  Windows (siehe [Übersicht](README.md), „So klappt
  die Anmeldung im Browser"). Oder „API key" wählen
  und den Schlüssel einfügen.
- **Anthropic:** „API key" wählen und den Schlüssel
  aus der Claude Console einfügen. So landet er in
  OpenCodes eigener Datei — und nicht als
  `ANTHROPIC_API_KEY` in Ihrer Shell, wo er Claude
  Code auf Token-Abrechnung umstellen würde (siehe
  [Anthropic](anthropic.md)).
- **GitHub Copilot:** OpenCode zeigt einen Code und
  die Adresse `https://github.com/login/device`;
  im Browser unter Windows eingeben.

Den Befehl können Sie mehrfach ausführen, für jeden
Anbieter einmal. Alle Zugänge liegen in
`~/.local/share/opencode/auth.json` — nicht
weitergeben.

### Starten und Modell wählen

OpenCode liest und ändert Dateien in dem Ordner, in
dem Sie es starten, und führt dort Befehle aus.
Deshalb immer in einen Projektordner wechseln:

```bash
cd ~/source/<Bereich>/<Projekt>
opencode
```

In der Oberfläche `/models` eingeben und ein Modell
auswählen; die Kennungen haben die Form
`anbieter/modell`, zum Beispiel
`openrouter/<modellname>`. OpenCode merkt sich die
Wahl. Mit `/connect` erreichen Sie die
Anbieter-Anmeldung auch aus der Sitzung heraus.
Verlassen mit `/exit`.

Gespräche speichert OpenCode lokal in Ihrem
Home-Verzeichnis; eine feste Konfiguration
(Standardmodell, erlaubte Modelle) können Sie bei
Bedarf in `~/.config/opencode/opencode.json` ablegen —
nötig ist das nicht.

## Prüfen

```bash
opencode auth list
```

listet die angemeldeten Anbieter.

```bash
opencode models openrouter
```

zeigt die Modelle, die über diesen Anbieter verfügbar
sind (ohne Argument: alle Anbieter). Erscheint eine
Liste, ist der Zugang gültig.

## Typische Fehler

- **`opencode` startet, aber bei der ersten Frage kommt
  „no providers configured" oder eine
  Anmeldefehlermeldung** → Kein Anbieter angemeldet
  oder Schlüssel ungültig. `opencode auth list`
  prüfen, mit `opencode auth login` nachholen.
- **Modell aus der Liste antwortet mit `402` oder
  `429`** → Guthaben oder Tageslimit beim Anbieter
  erschöpft; siehe [OpenRouter](openrouter.md). Anderes
  Modell wählen.
- **Sie finden keine Anmeldung mit dem Claude-Abo** →
  Gibt es nicht mehr, siehe oben. API-Schlüssel oder
  OpenRouter nehmen; für das Abo ist Claude Code da.
- **Copilot-Modelle fehlen oder lehnen ab** → Der
  Studierenden-Plan erlaubt eventuell keine
  Drittanbieter-Agenten (siehe oben). Nehmen Sie für
  OpenCode einen anderen Anbieter; Copilot nutzen Sie
  über die Copilot CLI.
- **Anbieter entfernen** → `opencode auth logout`
  und den Anbieter wählen.
- **Modellliste veraltet** → `opencode models --refresh`
  lädt die Liste neu.

## Wenn etwas nicht geht

Erst „Typische Fehler" oben, dann `opencode auth list`
und `opencode models`. Meist liegt es nicht an
OpenCode, sondern am Anbieter dahinter — die Lösung
steht dann auf dessen Seite ([OpenRouter](openrouter.md),
[OpenAI](openai.md), [Anthropic](anthropic.md),
[GitHub](github.md)). Sonst wenden Sie sich an die
Betreuung Ihrer Lehrveranstaltung, mit Anbieter,
Modellkennung und Meldung — ohne Inhalte aus
`~/.local/share/opencode/auth.json`.
