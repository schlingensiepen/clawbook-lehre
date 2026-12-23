# Werkzeuge im clawbook-Container

Diese Sitzung läuft in clawbook, einem Linux-Container (Debian) für die
Arbeit mit KI-Agenten. Benutzer `student`, Home `/home/student`, Projekte
unter `~/source`. Antworten an die Nutzerin oder den Nutzer auf Deutsch,
sofern nicht anders gewünscht.

- `clawbook`: Verwaltung des Containers. `clawbook check` prüft die
  Werkzeuge, `clawbook pakete katalog` zeigt Kurse und Technikpakete,
  `clawbook agenten status` zeigt MCP-Server, Skills und Schlüssel der
  Agenten.
- `wsm` (WorkspaceManager): legt Projekte unter `~/source` an, startet
  Agenten in tmux; `wsm update` wandelt Dokumente aus `raw/` nach `input/`.
- Playwright: `playwright-cli` steuert Chromium von der Kommandozeile
  (Skill `playwright-cli`, sparsam im Kontext); der MCP-Server `playwright`
  bietet dasselbe als Werkzeuge an. Der einzige Browser im Image ist das
  Chromium von Debian; ein Fenster gibt es nur auf dem Remotedesktop.
  Eigene Playwright-Skripte müssen ihn angeben, sonst findet
  `chromium.launch()` keinen Browser: `executablePath:
  '/usr/lib/chromium/chromium'` (Python: `executable_path=…`). Nicht
  `playwright install` aufrufen.
- NotebookLM: `notebooklm` (Skill `notebooklm`). Anmeldung macht die
  Nutzerin oder der Nutzer selbst mit `clawbook notebooklm` (Chromium auf
  dem Remotedesktop; nicht `notebooklm login`).
- graphify: Wissensgraph aus Code und Dokumenten (Skill `graphify`,
  Ausgabe in `graphify-out/`).
- `uv` für Python-Projekte (`uv add`, `uv run`), Python 3, Node.js mit
  npm, `gh` (GitHub CLI), git, tmux. Ein Python-Werkzeug einmal ausführen:
  `uvx <paket>`. Für alle Projekte installieren (ohne die beiden Angaben
  zielt `uv tool install` auf einen Ordner des Images und scheitert mit
  „Permission denied“):
  `UV_TOOL_DIR=~/.local/share/uv/tools UV_TOOL_BIN_DIR=~/.local/bin uv tool install <paket>`
- Systemweite Installationen (`apt`, `pip install` ins System,
  `npm install -g`) gehen bei einem neuen Image verloren. Abhängigkeiten
  gehören ins Projekt. Ein Node-Werkzeug für alle Projekte kommt ins Home:
  `npm install -g --prefix ~/.local <paket>`; `~/.local/bin` steht in jedem
  Terminal im Suchpfad.
- Weitere Werkzeuge (Java, .NET, Datenbanken, PlatformIO …) kommen als
  Technikpaket: `clawbook pakete add <name> --yes` (nur nach Rückfrage bei
  der Nutzerin oder dem Nutzer). `clawbook pakete aktualisieren --yes`
  (ebenfalls nur nach Rückfrage) bringt Technikpakete, die sich selbst
  aktuell halten, auf die neueste Version.
  Installierte Technikpakete können eigene Hinweise mitbringen; sie stehen
  gegebenenfalls unter diesem Abschnitt.
