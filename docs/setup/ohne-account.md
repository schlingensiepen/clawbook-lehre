# Ohne Account: Playwright, Graphify, uv, Node.js, Python, wsm

Stand: 2026-12-23

> Die Anbieter ändern ihre Seiten, Menüs und Angebote
> laufend. Sieht etwas anders aus als hier beschrieben,
> suchen Sie den aktuellen Weg bitte selbst auf der
> Seite des Anbieters.

Diese Werkzeuge brauchen keinen Zugang bei einem
Anbieter. Sie sind im Image installiert und
funktionieren sofort. Damit die Agenten Playwright und
Graphify auch benutzen können, trägt clawbook sie bei
allen Agenten ein (Claude Code, Codex, Copilot CLI,
OpenCode, Antigravity) — Sie müssen dafür nichts tun.
Wie das geht und wie Sie es prüfen, steht in der
[Agenten-Ausstattung](../agenten-ausstattung.md).

**Kosten:** keine. (Graphify nutzt für Dokumente das
Modell Ihres Agenten, also dessen Kontingent.)

## Beim Anbieter

Nichts zu tun.

## Im clawbook

### Playwright: Browser für den Agenten

Playwright steuert einen Browser ohne Fenster
(Chromium ist im Image). Damit kann ein Agent
Webseiten lesen, Formulare ausfüllen, Screenshots
machen. Es gibt zwei Wege, und der erste ist der
sparsamere:

**`playwright-cli`** — ein Kommandozeilen-Werkzeug,
das der Agent wie jeden anderen Befehl aufruft. Es
belastet den Kontext des Agenten (seinen
„Arbeitsspeicher“ an Text) deutlich weniger als der
MCP-Server, weil keine großen Werkzeugbeschreibungen
geladen werden. Die Agenten erfahren davon über einen
**Skill** — eine kurze Anleitung.

**Das erledigt clawbook:** Es richtet den Skill
`playwright-cli` bei allen Agenten in Ihrem
Home-Verzeichnis ein (`~/.claude/skills`,
`~/.agents/skills`, `~/.gemini/config/skills`); die
Agenten finden ihn damit in jedem Projekt.

**Falls die Automatik nicht geht** oder Sie den Skill in
einem einzelnen Projekt haben wollen (im
Projektordner):

```bash
cd ~                       # oder: cd ~/source/<Bereich>/<Projekt>
PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 playwright-cli install --skills
```

Die Variable davor verhindert, dass der Befehl nebenbei
einen eigenen Browser aus dem Netz lädt; den brauchen
Sie nicht (siehe „Welcher Browser“ unten).

Danach reicht es, den Agenten zu bitten: „Öffne mit
playwright-cli die Seite … und sag mir, was dort
steht.“ Von Hand sieht das so aus:

```bash
playwright-cli open https://example.org
playwright-cli snapshot        # Seite als Text mit Element-Kennungen
playwright-cli close
```

**Playwright-MCP** — der MCP-Server, wenn der Agent
länger auf einer Seite arbeiten soll und den Zustand
zwischen Schritten halten muss.

**Das erledigt clawbook:** Es trägt den Server
`playwright` bei allen Agenten ein, als
`playwright-mcp --headless` mit einem eigenen
Browser-Profil je Agent (`--user-data-dir`). So können
mehrere Agenten gleichzeitig den Browser benutzen, und
Anmeldungen auf Webseiten bleiben je Agent erhalten;
Einzelheiten in der
[Agenten-Ausstattung](../agenten-ausstattung.md).

**Falls die Automatik nicht geht**, für Claude Code von
Hand (die anderen Agenten: siehe
[Agenten-Ausstattung](../agenten-ausstattung.md)):

```bash
claude mcp add -s user playwright -- playwright-mcp --headless
```

`--headless` heißt: ohne Fenster. Ohne diese Option
würde Playwright ein Browserfenster auf dem Bildschirm
des Containers öffnen — das ist nur zum Zuschauen per
Remote-Desktop nützlich. Dasselbe gilt für
`playwright-cli open --headed …`: Das Fenster erscheint
auf dem Bildschirm des Containers (siehe
[Installation](../installation.md), Abschnitt 6).

**Welcher Browser:** Im Image gibt es genau einen
Browser, das Chromium von Debian
(`/usr/lib/chromium/chromium`). Die Browser, die
Playwright sonst selbst herunterlädt („Chrome for
Testing“), sind nicht enthalten: Ihre Lizenz erlaubt es
nicht, sie in einem Image weiterzugeben. Beide Werkzeuge
nähmen von sich aus Google Chrome; die Variablen
`PLAYWRIGHT_MCP_BROWSER=chromium` und
`PLAYWRIGHT_MCP_EXECUTABLE_PATH=/usr/lib/chromium/chromium`
(im Image gesetzt) stellen sie auf das Chromium von
Debian um.

### Playwright in eigenen Skripten

Schreiben Sie selbst ein Skript mit Playwright, findet
ein schlichtes `chromium.launch()` keinen Browser
(„Executable doesn't exist … please run playwright
install“). Geben Sie den Browser des Images an. Die
Variablen oben gelten nur für `playwright-cli` und den
MCP-Server, nicht für eigene Skripte.

Node.js (im Projekt: `npm install playwright`):

```js
const { chromium } = require('playwright');

(async () => {
  const browser = await chromium.launch({
    executablePath: '/usr/lib/chromium/chromium',
  });
  const page = await browser.newPage();
  await page.goto('https://example.org');
  console.log(await page.title());
  await browser.close();
})();
```

Python (im Projekt: `uv add playwright`):

```python
from playwright.sync_api import sync_playwright

with sync_playwright() as p:
    browser = p.chromium.launch(executable_path="/usr/lib/chromium/chromium")
    page = browser.new_page()
    page.goto("https://example.org")
    print(page.title())
    browser.close()
```

Für Tests mit `@playwright/test` steht die Angabe einmal
in `playwright.config.js`:

```js
module.exports = {
  use: { launchOptions: { executablePath: '/usr/lib/chromium/chromium' } },
};
```

Nehmen Sie den Pfad `/usr/lib/chromium/chromium`, nicht
`/usr/bin/chromium`: Das zweite ist ein Startskript, mit
dem Playwright nicht zurechtkommt. Ein Fenster sehen Sie
mit `headless: false` (Python: `headless=False`) auf dem
Bildschirm des Containers.

Zwei Grenzen: Videoaufnahmen (`recordVideo`) brauchen
ein Hilfsprogramm, das Playwright zusammen mit seinen
eigenen Browsern lädt; es fehlt im Image. Und Firefox
oder WebKit gibt es im Image nicht. Brauchen Sie das,
können Sie die Browser von Playwright selbst
nachinstallieren (`npx playwright install chromium`
bzw. `firefox`, `webkit`). Sie landen dann in Ihrem
Home-Verzeichnis unter `~/.cache/ms-playwright`; für
„Chrome for Testing“ gelten die Bedingungen von Google.
Fehlen danach Systembibliotheken, meldet Playwright,
welche.

### Graphify: Wissensgraph aus Code und Dokumenten

Graphify liest ein Projekt (Code, Markdown, PDF) und
baut daraus einen Graphen aus Begriffen und ihren
Beziehungen, den der Agent dann befragen kann. Code
wird lokal zerlegt, ohne Modell; für Dokumente nutzt
Graphify das Modell des Agenten, in dem es läuft.

**Das erledigt clawbook:** Es richtet den Skill
`graphify` bei allen Agenten ein, für jeden in der
passenden Fassung. In Claude Code gibt es damit den
Befehl `/graphify .`, der den Graphen des aktuellen
Projektordners nach `graphify-out/` schreibt; die
anderen Agenten bitten Sie einfach darum („Baue mit
graphify einen Graphen dieses Projekts“).

**Falls die Automatik nicht geht:** von Hand, in einem
leeren Ordner (manche Fassungen legen zusätzlich
Dateien im aktuellen Ordner an; `--platform claude`
hängt außerdem einen Abschnitt an `~/.claude/CLAUDE.md`
an):

```bash
cd "$(mktemp -d)"
graphify install --platform claude    # bzw. agents, antigravity
```

Auch ohne Agent, im Projektordner:

```bash
cd ~/source/<Bereich>/<Projekt>
graphify .                       # Graph bauen
graphify explain "<Begriff>"     # einen Knoten erklären
graphify path "<Begriff A>" "<Begriff B>"
```

### uv, Python, Node.js

Alles installiert und direkt nutzbar:

```bash
python --version
uv --version
node --version
npm --version
```

**Eigene Pakete** installieren Sie nicht ins System,
sondern in Ihr Projekt oder Ihr Home-Verzeichnis.
Grund: Das System liegt im Image und wird bei einer
neuen Image-Version ersetzt; Ihr Home-Verzeichnis
bleibt.

Python-Projekt mit `uv` (schneller Ersatz für `pip`
und `venv`):

```bash
cd ~/source/<Bereich>/<Projekt>
uv init          # nur bei neuem Projekt: pyproject.toml anlegen
uv add requests  # Abhängigkeit hinzufügen
uv run python main.py
```

`uv` legt dabei eine virtuelle Umgebung `.venv` im
Projekt an, ein eigener Python-Ordner nur für dieses
Projekt. Ein Python-Werkzeug (zum Beispiel einen Linter)
einmal ausführen, ohne es zu installieren:

```bash
uvx ruff check .
```

Dauerhaft für alle Projekte installieren Sie es in Ihr
Home:

```bash
UV_TOOL_DIR=~/.local/share/uv/tools UV_TOOL_BIN_DIR=~/.local/bin uv tool install ruff
```

Die beiden Angaben vor `uv` gehören dazu: Ohne sie will
`uv tool install` in einen Ordner des Images schreiben
und bricht mit „Permission denied“ ab. Mit ihnen liegt
das Werkzeug in Ihrem Home, übersteht also ein neues
Image, und `~/.local/bin` steht in jedem Terminal im
Suchpfad.

Node.js-Projekt:

```bash
cd ~/source/<Bereich>/<Projekt>
npm init -y
npm install <paket>
```

`npm install -g` (global) vermeiden; global
installierte Pakete liegen im Image und gehen beim
nächsten Image-Update verloren. Soll ein Node-Werkzeug
in jedem Projekt verfügbar sein, installieren Sie es in
Ihr Home:

```bash
npm install -g --prefix ~/.local <paket>
```

Das Programm liegt dann unter `~/.local/bin`. Dieser
Ordner steht ab Version 0.11 in jedem Terminal im
Suchpfad, auch im Terminal von VS Code und in tmux; ein
neues Terminal brauchen Sie dafür nicht.

### WorkspaceManager wsm

`wsm` verwaltet Ihre Projekte: Er legt sie unter
`~/source` an, erzeugt das Repository auf GitHub
(über `gh`), startet Claude Code darin in einer
tmux-Sitzung und wandelt mit `wsm update` Dokumente
aus `raw/` um (dafür braucht er den Docling-Server des
Kurses, siehe [Kurs-Dienste](kurs-dienste.md)).

**Zuerst [GitHub](github.md) einrichten**, dann `wsm`
zum ersten Mal starten. Grund: Beim ersten Start liest
`wsm` Ihren GitHub-Benutzernamen aus `gh` sowie Name
und E-Mail aus `git config` und schreibt sie in
`~/.workspacemanager.yml`. Die GitHub-Anmeldung bietet
Ihnen der Container schon beim ersten `ssh clawbook`
an. Haben Sie sie übersprungen, fragt `wsm` beim
ersten Start zuerst danach („1 Jetzt bei GitHub
anmelden (empfohlen)“ oder „2 Abbrechen“). Brechen Sie
ab, warnt `wsm`, dass sonst „student“ als GitHub-Name
eingetragen wird, und fragt „Trotzdem mit wsm
fortfahren? [j/N]“. Enter heißt nein: `wsm` startet
nicht, und Sie melden sich mit `clawbook github login`
an. Mit `j` geht es weiter — dann fragt `wsm` nach dem
Benutzernamen und trägt ohne Eingabe `student` ein,
also einen falschen Namen, und das Anlegen von
Repositories auf GitHub scheitert. Passiert das doch,
tragen Sie den richtigen Namen unter `locations → git → user` in die
Datei ein (`code ~/.workspacemanager.yml` im
VS-Code-Terminal).

```bash
wsm            # Menü
wsm --help     # alle Befehle
```

Die Einstellungen liegen in `~/.workspacemanager.yml`;
voreingestellt sind Bereiche unter `~/source`, etwa
`~/source/github` für eigene Projekte, `~/source/samples`
und `~/source/sandbox`.

**Ältere Konfiguration:** Hat eine frühere Version von
`wsm` die Datei angelegt, kennt sie nur den einen Ordner
`~/source`. Das erkennt der Container und fragt einmal —
im `clawbook`-Menü nach der GitHub-Prüfung oder beim
nächsten Start von `wsm`: „Ihre
WorkspaceManager-Konfiguration (~/.workspacemanager.yml)
ist veraltet … Konfiguration jetzt erneuern? [J/n]“.
Mit Enter wird die alte Datei als
`~/.workspacemanager.yml.alt-<Datum>` gesichert, und
`wsm` schreibt seine neue Standard-Konfiguration mit
Ihrem GitHub-Namen. Ihre Projekte unter `~/source`
bleiben, wo sie sind; eigene Änderungen aus der alten
Datei (etwa eine Docling-Adresse) übertragen Sie von
Hand. Mit `n` bleibt alles, wie es ist, und die Frage
kommt nicht wieder; später erneuern Sie mit
`clawbook wsm erneuern`. Die Erneuerung braucht die
GitHub-Anmeldung. Eine
tmux-Sitzung, die `wsm` gestartet hat, verlassen Sie mit
`Strg+B`, dann `D` — sie läuft weiter (siehe
[Übersicht](README.md), „Wie Sie ein Programm wieder
verlassen“).

Hinweis zur Zwischenablage: `wsm` kann unter Windows
Dateien aus der Zwischenablage nach `raw/` übernehmen.
Im Container geht das nicht — Programme im Container
sehen die Windows-Zwischenablage nicht. Davon
unberührt ist das Kopieren und Einfügen von **Text im
Terminal**, das funktioniert. Dateien für `raw/`
legen Sie direkt dort ab, zum Beispiel per Ziehen in
den Explorer von VS Code oder über den
Austauschordner (siehe [Installation](../installation.md),
Abschnitt 7).

## Prüfen

```bash
clawbook check
```

zeigt jede Zeile mit Version — `playwright-cli`,
`playwright-mcp`, `graphify`, `python`, `uv`, `node`
müssen dabei sein. Außerdem:

```bash
clawbook agenten       # playwright, playwright-cli, graphify: überall „ja“
claude mcp list        # playwright: Connected
wsm config --validate  # Konfiguration gültig
```

In Claude Code zeigt `/mcp` den Playwright-Server und
`/graphify` erscheint in der Befehlsliste, wenn Sie
`/` tippen.

## Typische Fehler

- **`claude mcp list` zeigt `playwright` als „Failed
  to connect“** → Eintrag prüfen mit
  `claude mcp get playwright`: der Befehl muss
  `playwright-mcp` mit `--headless` sein. Sonst
  `clawbook agenten sync` aufrufen; das trägt den
  Server neu ein.
- **Der Browser startet nicht („Executable doesn't
  exist“, „is not installed“ oder „Chromium
  distribution 'chrome' is not found“)** → Bei
  `playwright-cli` und dem MCP-Server: `env | grep
  PLAYWRIGHT` prüfen. `PLAYWRIGHT_MCP_BROWSER` muss
  `chromium` sein, `PLAYWRIGHT_MCP_EXECUTABLE_PATH` muss
  `/usr/lib/chromium/chromium` sein. Fehlt eine der
  beiden, ist das Image älter als diese Anleitung: Image
  aktualisieren ([Pflege](../pflege.md), Abschnitt 3).
  Danach `clawbook agenten sync`. In einem eigenen
  Skript: `executablePath` angeben, siehe „Playwright in
  eigenen Skripten“.
- **`/graphify` fehlt in Claude Code** → Claude Code
  lief schon, als clawbook den Skill eingerichtet hat.
  Claude Code beenden (`/exit`) und neu starten. Zeigt
  `clawbook agenten` bei `graphify` kein „ja“:
  `clawbook agenten sync`.
- **`graphify .` bricht bei PDFs ab oder fragt nach
  einem Schlüssel** → Für Dokumente braucht Graphify
  ein Modell. Nutzen Sie `/graphify .` innerhalb von
  Claude Code (dann nimmt es dessen Modell) statt
  `graphify .` von der Kommandozeile.
- **`pip install` meldet „externally-managed-environment“**
  → Debian schützt das System-Python. Nehmen Sie
  `uv add` im Projekt; für Werkzeuge `uvx` oder
  `uv tool install` wie unter „uv, Python, Node.js“ oben.
- **`wsm` meldet „Konfigurationsdatei nicht
  gefunden“** → Die Datei wurde gelöscht. `wsm`
  erneut starten; es legt sie neu an. Oder
  `wsm config --init` für die Abfrage aller Werte.
- **`wsm` kann kein Repository auf GitHub anlegen** →
  `clawbook github status` prüfen (siehe
  [GitHub](github.md)) und den Benutzernamen in
  `~/.workspacemanager.yml` mit Ihrem GitHub-Namen
  vergleichen.

## Wenn etwas nicht geht

Erst „Typische Fehler“ oben, dann `clawbook check`:
Steht dort `FEHLT`, liegt es am Image — melden. Sonst
`clawbook agenten`, `claude mcp list`,
`claude mcp get playwright` und
`wsm config --validate`. Bei `wsm` hilft oft schon ein
Blick in `~/.workspacemanager.yml` (GitHub-Name,
Einrückung). Sonst wenden Sie sich an die Betreuung
Ihrer Lehrveranstaltung, mit Befehl und vollständiger
Meldung.
