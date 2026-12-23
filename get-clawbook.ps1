# clawbook-lehre - entry point.
#
# Usage (PowerShell, no administrator rights needed):
#   irm https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/main/get-clawbook.ps1 | iex
#
# Downloads the current management script to %LOCALAPPDATA%\clawbook and
# starts it. Everything else is decided in its menu. Running the command
# again always fetches the newest version.
#
# Optional, for tests and power users (set before running the command):
#   $env:CLAWBOOK_ACTION = 'status'   # start|update|export|import|ssh|status|stop|reset|vscode|vscode-install|pakete
#   $env:CLAWBOOK_KURS   = 'kurs-inf' # VSCodePack for vscode/vscode-install (clawbook = base pack)
#   $env:CLAWBOOK_BUCH   = 'standard' # book to work on without being asked (several clawbooks on one computer)
#   $env:CLAWBOOK_IMAGE  = 'ghcr.io/schlingensiepen/clawbook-lehre:v0.4.0-rc.1'
#   $env:CLAWBOOK_REF    = 'mein-branch'  # branch or tag to load files from (default main)
# CLAWBOOK_REF stays in the environment of the started script, which builds
# its own download links (e.g. course descriptions) from it as well. To test
# a branch, also fetch this file from it:
#   irm https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/<ref>/get-clawbook.ps1 | iex
# A ref other than main is a test: its script goes to clawbook-test.ps1, so
# clawbook.ps1 and the start menu entries that start it stay as they are.

& {
  $ErrorActionPreference = 'Stop'
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

  $ref = if ($env:CLAWBOOK_REF) { "$env:CLAWBOOK_REF".Trim() } else { 'main' }
  if ($ref -notmatch '^[A-Za-z0-9._/-]+$') {
    # Kept ASCII-only (irm | iex): umlauts written as [char] codes.
    throw "CLAWBOOK_REF enth$([char]0xE4)lt unzul$([char]0xE4)ssige Zeichen: $ref"
  }
  $base = "https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/$ref/windows"
  $dir = Join-Path $env:LOCALAPPDATA 'clawbook'
  $name = if ($ref -ne 'main') { 'clawbook-test.ps1' } else { 'clawbook.ps1' }
  $target = Join-Path $dir $name
  New-Item -ItemType Directory -Force -Path $dir | Out-Null

  if ($ref -ne 'main') {
    Write-Host "clawbook: Testmodus, lade aus $ref" -ForegroundColor Yellow
    Write-Host "clawbook: Die normale Fassung und ihre Eintr$([char]0xE4)ge im Startmen$([char]0xFC) bleiben unver$([char]0xE4)ndert." -ForegroundColor Yellow
  }
  Write-Host 'clawbook: lade das Verwaltungs-Skript ...'
  $tmp = "$target.download"
  # The download replaces the present copy only if it is the script: not
  # empty, no HTML error page (proxy, login portal), complete (it parses).
  $why = ''
  try {
    Invoke-WebRequest -UseBasicParsing -Uri "$base/clawbook.ps1" -OutFile $tmp
    $text = [IO.File]::ReadAllText($tmp)
    $tokens = $null; $errors = $null
    [void][Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$errors)
    # The web page first: error pages of a proxy are short as well.
    if ($text.Trim().Length -eq 0) { $why = 'die Datei ist leer' }
    elseif ($text -match '(?i)^\W*<(!doctype|html)') { $why = 'statt des Skripts kam eine Webseite (Proxy oder Anmeldeseite?)' }
    elseif ($text.Trim().Length -lt 10000) { $why = 'die Datei ist zu kurz' }
    elseif ($text -notmatch 'clawbook-lehre' -or $text -notmatch '(?m)^param\(') { $why = 'die Datei ist nicht das Skript' }
    elseif ($text -notmatch 'Unerwarteter Fehler[^\r\n]*\r?\n\}\s*\z') { $why = "die Datei ist unvollst$([char]0xE4)ndig" }
    elseif ($errors -and $errors.Count -gt 0) { $why = "die Datei ist unvollst$([char]0xE4)ndig" }
  } catch { $why = $_.Exception.Message }
  if ($why) {
    Remove-Item -Force $tmp -ErrorAction SilentlyContinue
    if (-not (Test-Path -LiteralPath $target)) {
      throw "clawbook: Das Verwaltungs-Skript lie$([char]0xDF) sich nicht laden ($why). Pr$([char]0xFC)fen Sie die Internetverbindung und versuchen Sie es erneut."
    }
    Write-Host "clawbook: Das Verwaltungs-Skript lie$([char]0xDF) sich nicht laden ($why)." -ForegroundColor Yellow
    Write-Host 'clawbook: Es startet die vorhandene Fassung.' -ForegroundColor Yellow
  } else {
    Move-Item -Force $tmp $target
  }

  # Process-scoped bypass: works without administrator rights and does not
  # change the machine's execution policy.
  $shell = (Get-Process -Id $PID).Path
  $params = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $target)
  if ($env:CLAWBOOK_ACTION) { $params += @('-Action', $env:CLAWBOOK_ACTION) }
  if ($env:CLAWBOOK_IMAGE) { $params += @('-Image', $env:CLAWBOOK_IMAGE) }
  if ($env:CLAWBOOK_KURS) { $params += @('-Kurs', $env:CLAWBOOK_KURS) }
  if ($env:CLAWBOOK_BUCH) { $params += @('-Buch', $env:CLAWBOOK_BUCH) }
  & $shell @params
}
