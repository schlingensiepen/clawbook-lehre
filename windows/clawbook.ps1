<#
.SYNOPSIS
  clawbook-lehre - Arbeitsrechner für die Arbeit mit KI-Agenten unter Windows.

.DESCRIPTION
  Verwaltet den clawbook-Container über WSLC (WSL-Container), ohne
  Administrator-Rechte:
    - Image holen, Container und Home-Volume anlegen und starten
    - SSH-Schlüssel nach Windows holen und SSH für VS Code einrichten
    - das Home sichern (mitnehmen), importieren, zurücksetzen
    - je Kurs ein portables VS Code (VSCodePack) bei Microsoft laden,
      einrichten und mit dem Container verbinden
    - das Menü für Kurse und Technikpakete im Container öffnen
    - tmux-helper laden und starten (tmux-Sitzungen des Containers als
      Tabs im Windows Terminal)
    - mehrere clawbooks ("Bücher") auf einem Rechner führen: je Buch ein
      Ordner %USERPROFILE%\clawbook\<name> mit Austauschordner,
      Sicherungen und Steckbrief buch.json; das erste Buch heißt standard

  Normalerweise startet man es über den Befehl von der Startseite des
  Repositorys; ohne Parameter erscheint ein Menü.

  Umgebungsvariable CLAWBOOK_NOPAUSE=1: bei Fehlern nicht auf Enter warten
  (für automatische Tests).
  Umgebungsvariable CLAWBOOK_REF: Branch oder Tag des Repositorys, aus dem
  Dateien geladen werden (Vorgabe main; für Tests).
  Umgebungsvariable CLAWBOOK_NEWWINDOW=1: setzt das Skript selbst im neuen
  Fenster nach einem WSL-Update; es öffnet dann kein weiteres.
  Umgebungsvariable CLAWBOOK_HOSTNAME=0: Container ohne festen
  Rechnernamen anlegen (falls wslc die Option --hostname ablehnt).

.PARAMETER Action
  start, update, export, import, ssh, status, stop, reset, vscode,
  vscode-install, pakete - ohne Angabe: Menü.

.PARAMETER Kurs
  Kennung eines VSCodePacks für -Action vscode bzw. vscode-install
  (z. B. kurs-inf; clawbook = Grundpack). Ohne Angabe: vscode fragt bei
  mehreren Packs nach, vscode-install richtet alle passend zum Container ein.

.PARAMETER Image
  Image, Vorgabe ghcr.io/schlingensiepen/clawbook-lehre:latest

.PARAMETER File
  Sicherungsdatei für -Action import bzw. Zieldatei oder Zielordner für
  -Action export.

.PARAMETER Buch
  Name des Buchs, mit dem gearbeitet wird (z. B. standard). Ohne Angabe
  fragt das Skript, sobald es mehr als ein Buch gibt.
#>
# Invoke-Wslc and Invoke-WslcWithDots forward wslc command lines verbatim,
# so their arguments are positional by design.
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingPositionalParameters', '')]
[CmdletBinding()]
param(
  [ValidateSet('', 'start', 'update', 'export', 'import', 'ssh', 'status', 'stop', 'reset', 'vscode', 'vscode-install', 'pakete')]
  [string]$Action = '',
  [string]$Image = 'ghcr.io/schlingensiepen/clawbook-lehre:latest',
  [string]$File = '',
  [ValidatePattern('(?-i)^$|^[a-z0-9][a-z0-9-]{0,63}$')]
  [string]$Kurs = '',
  [ValidatePattern('(?-i)^$|^[a-z0-9]([a-z0-9-]{0,22}[a-z0-9])?$')]
  [string]$Buch = ''
)

$ErrorActionPreference = 'Stop'

# --- Settings -------------------------------------------------------------
# Several clawbooks ("Bücher", books) can live on one computer. A book is a
# folder %USERPROFILE%\clawbook\<name>\ with its exchange folder, its
# backups and its description buch.json (container, volume, ports, SSH
# host). The first book "standard" keeps all names of an installation from
# before there were books. The values marked "active book" are set by
# Set-ActiveBook; here they hold those of the book "standard".
$DefaultBook = 'standard'
$BookNamePattern = '^[a-z0-9]([a-z0-9-]{0,22}[a-z0-9])?\z'
$BookFileName = 'buch.json'
$BookName = $DefaultBook          # active book
$Container = 'clawbook'           # active book
$Volume = 'clawbook-home'         # active book
$VolumeBytes = '100000000000'
$DefaultSshPort = 2222
$DefaultRdpPort = 3390
$SshPort = $DefaultSshPort        # active book
$RdpPort = $DefaultRdpPort        # active book
$SshHost = 'clawbook'             # active book: Host in ~/.ssh/config
$HelperImage = 'debian:trixie-slim'
# The container gets its name as fixed host name (wslc run --hostname).
# CLAWBOOK_HOSTNAME=0 switches that off, should a wslc version refuse it.
$FixedHostName = ($env:CLAWBOOK_HOSTNAME -ne '0')
$MinWslc = [version]'3.0.1'

$AppDir = Join-Path $env:LOCALAPPDATA 'clawbook'
$LogDir = Join-Path $AppDir 'logs'
$UserDir = Join-Path $env:USERPROFILE 'clawbook'
$BookDir = Join-Path $UserDir $DefaultBook            # active book
$ExchangeDir = Join-Path $BookDir 'austausch'         # active book
$BackupDir = Join-Path $BookDir 'sicherungen'         # active book
# Where the two folders lay before there were books. The book "standard"
# goes on using them until they have moved (Invoke-BookMigration).
$LegacyExchangeDir = Join-Path $UserDir 'austausch'
$LegacyBackupDir = Join-Path $UserDir 'sicherungen'
# Exchange folder the container of the active book was created with (from
# buch.json). The folder is a bind mount, so a container created with
# another folder has to be created anew.
$ExchangeRecorded = ''
# Name of the book used last (default of the question at the start).
$LastBookFile = Join-Path $AppDir 'buch.txt'
$SshDir = Join-Path $env:USERPROFILE '.ssh'
$SshConfig = Join-Path $SshDir 'config'
$KeyFile = Join-Path $SshDir 'clawbook'                 # active book
$KnownHosts = Join-Path $SshDir 'known_hosts_clawbook'  # active book
# The marker lines must stay byte-identical: they locate existing blocks.
# Other books carry their SSH host in place of "clawbook".
$MarkBegin = '# >>> clawbook (verwaltet von clawbook.ps1 - nicht von Hand aendern)'  # active book
$MarkEnd = '# <<< clawbook'                                                         # active book

# VSCodePack: one portable VS Code per installed course plus the base pack
# "clawbook". The course description comes from the CLI
# in the container; the base pack falls back to the product repository.
$PackRoot = Join-Path $AppDir 'vscode'
# Former single course id; no longer used and removed on start.
$CourseFile = Join-Path $AppDir 'kurs.txt'
# Id of the pack started last (default in the selection of menu [9]).
$LastPackFile = Join-Path $PackRoot 'zuletzt.txt'
# One VS Code download per version, shared by all packs of one run.
$DownloadDir = Join-Path $PackRoot '_download'
$PackIdPattern = '^[a-z0-9][a-z0-9-]{0,63}$'
$DefaultCourse = 'clawbook'
$DefaultFolder = '/home/student/source'
# Branch or tag for raw downloads (tests); checked in the main part.
$Ref = if ($env:CLAWBOOK_REF) { "$env:CLAWBOOK_REF".Trim() } else { 'main' }
$RawBase = "https://raw.githubusercontent.com/schlingensiepen/clawbook-lehre/$Ref"
# Test mode (another branch or tag): get-clawbook.ps1 keeps that copy of
# this script in its own file, and the start menu entries stay untouched,
# so the normal installation keeps starting the normal version.
$TestMode = ($Ref -ne 'main')
$ScriptName = if ($TestMode) { 'clawbook-test.ps1' } else { 'clawbook.ps1' }
$ShortcutHinted = $false
$CourseWebBase = "$RawBase/windows/vscodepack"
$VsCodeApi = 'https://update.code.visualstudio.com/api/update/win32-x64-archive/stable/latest'
$VsCodeLatest = 'https://update.code.visualstudio.com/latest/win32-x64-archive/stable'
$ShortcutBase = 'clawbook VS Code'
$StartMenuDir = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
# Longest wait for the package restore in the container (after an update
# or import) before VS Code starts anyway.
$RestoreWaitMinutes = 10
$RestoreWaited = $false
$PacksSynced = $false
$LeaveMenu = $false

# tmux-helper (Open-TmuxTabs): opens the tmux sessions of the container as
# tabs in Windows Terminal. A separate project (Apache-2.0); menu [12]
# fetches its exe from the GitHub releases on first use. Version and
# SHA-256 are fixed here, so the check does not rest on the place the
# file comes from; a new release of tmux-helper arrives with a new
# version of this script.
$TmuxHelperVersion = 'v2.0.0'
$TmuxHelperSha256 = '5913fbc6c5c969dcf8f4c6424b13e1aa5a7f42874a843afbdf312cc605881f34'
$TmuxHelperDir = Join-Path $AppDir 'tmux-helper'
$TmuxHelperExe = Join-Path $TmuxHelperDir 'open-tmux-tabs.exe'
$TmuxHelperTagFile = Join-Path $TmuxHelperDir 'version.txt'
$TmuxHelperReleases = 'https://github.com/schlingensiepen/tmux-helper/releases'
# Its host list: a JSON list of { ssh_target, display_name, last_used, use_count }.
$TmuxHelperHosts = Join-Path $env:APPDATA 'Open-TmuxTabs\hosts.json'

# Lowest interface version of the CLI "clawbook" in the container this
# script uses; older images get the old way and a hint to update.
# Interface 1 (0.7): status, key show, stand. Interface 2 (0.9): kurse,
# merged "kurs vscode", pakete, status with wiederherstellung; the course
# packs need it, older images only get the base pack.
$MinInterface = 1
$MinInterfaceCourses = 2
$OldImageHinted = $false

# Shown whenever the container does not come up in time.
$TimeoutHint = "Der Container braucht länger als sonst. Warten Sie eine Minute und wählen Sie dann im Menü [1] ‚starten und verbinden‘."
$LongWaitHint = 'Das kann einige Minuten dauern – bitte nicht abbrechen.'

# The folders of the active book are created by Set-BookFolders.
foreach ($d in @($AppDir, $LogDir, $UserDir, $SshDir)) {
  New-Item -ItemType Directory -Force -Path $d | Out-Null
}
# One log file per run (date and time to the second in the name, so two
# runs within a minute do not mix); together with the file of this run the
# newest 30 remain.
$LogFile = Join-Path $LogDir ("clawbook-{0}.log" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
Get-ChildItem -LiteralPath $LogDir -Filter 'clawbook-*.log' -ErrorAction SilentlyContinue |
  Sort-Object LastWriteTime -Descending | Select-Object -Skip 29 |
  Remove-Item -Force -ErrorAction SilentlyContinue
$Utf8NoBom = New-Object Text.UTF8Encoding $false
$WslcPath = 'wslc'

# --- Helpers -------------------------------------------------------------
function Hide-Secret([string]$Text) {
  # Replaces every private key block (also a truncated one) by a placeholder.
  if (-not $Text) { return $Text }
  return [regex]::Replace($Text,
    '(?s)-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----.*?(?:-----END [A-Z0-9 ]*PRIVATE KEY-----|\z)',
    '[privater Schlüssel entfernt]')
}

function Log($Text) {
  # Central place for the log file: UTF-8, private keys always removed.
  $line = "{0} {1}`r`n" -f (Get-Date -Format 'HH:mm:ss'), (Hide-Secret "$Text")
  try { [IO.File]::AppendAllText($LogFile, $line, $Utf8NoBom) } catch { $null = $_ }
}
function Say($Text, $Color = 'Gray') { Write-Host $Text -ForegroundColor $Color; Log $Text }

function Wait-BeforeExit {
  # Keeps the window open so the message stays readable; never blocks tests.
  if ($env:CLAWBOOK_NOPAUSE -eq '1') { return }
  if (-not [Environment]::UserInteractive) { return }
  try { if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected) { return } }
  catch { return }
  $null = Read-Host 'Zum Beenden Enter drücken'
}
function Exit-WithError { Log '=== exit 1'; Wait-BeforeExit; exit 1 }
function Fail($Text) { Say "FEHLER: $Text" 'Red'; Say "Protokoll: $LogFile" 'Red'; Exit-WithError }

function Invoke-Wslc {
  # Runs wslc; returns @{ Code; Out }. Never throws on native stderr.
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $out = & $WslcPath @args 2>&1 | ForEach-Object { "$_" } | Out-String
  $code = $LASTEXITCODE
  $ErrorActionPreference = $prev
  Log ("wslc {0} -> {1}`n{2}" -f ($args -join ' '), $code, $out.Trim())
  return @{ Code = $code; Out = $out.Trim() }
}

function ConvertTo-ArgumentString([string[]]$List) {
  # Builds a Windows command line (CommandLineToArgvW rules) from single arguments.
  $quoted = foreach ($a in $List) {
    if ($a -eq '') { '""' }
    elseif ($a -match '[\s"]') {
      '"' + (($a -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
    } else { $a }
  }
  return ($quoted -join ' ')
}

function Invoke-WslcWithDots {
  # Like Invoke-Wslc, but prints a dot every five seconds while wslc runs.
  $list = @($args | ForEach-Object { "$_" })
  $outFile = [IO.Path]::GetTempFileName()
  $errFile = [IO.Path]::GetTempFileName()
  try {
    $p = Start-Process -FilePath $WslcPath -ArgumentList (ConvertTo-ArgumentString $list) `
      -NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
    $null = $p.Handle  # keeps ExitCode available after the process ends
    while (-not $p.WaitForExit(5000)) { Write-Host -NoNewline '.' }
    $p.WaitForExit()
    Write-Host ''
    $code = $p.ExitCode
    $out = ("{0}`n{1}" -f (Get-Content -Raw -Encoding UTF8 -LiteralPath $outFile),
      (Get-Content -Raw -Encoding UTF8 -LiteralPath $errFile)).Trim()
  } finally {
    Remove-Item -Force -LiteralPath $outFile, $errFile -ErrorAction SilentlyContinue
  }
  Log ("wslc {0} -> {1}`n{2}" -f ($list -join ' '), $code, $out)
  return @{ Code = $code; Out = $out }
}

function Invoke-Visible($FilePath, [string[]]$ArgList) {
  # Runs a program with its own output directly in the console (progress
  # stays visible); returns the exit code.
  Log ("{0} {1} (Ausgabe direkt im Fenster)" -f $FilePath, ($ArgList -join ' '))
  $p = Start-Process -FilePath $FilePath -ArgumentList (ConvertTo-ArgumentString $ArgList) -NoNewWindow -Wait -PassThru
  Log ("{0} {1} -> {2}" -f $FilePath, ($ArgList -join ' '), $p.ExitCode)
  return $p.ExitCode
}

function Test-NativeOk($FilePath, [string[]]$ArgList) {
  # True if the program runs and exits with 0; output is discarded.
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $null = & $FilePath @ArgList 2>&1; $ok = ($LASTEXITCODE -eq 0) }
  catch { $ok = $false }
  $ErrorActionPreference = $prev
  return $ok
}

function Read-YesNo($Prompt, [bool]$DefaultYes) {
  $a = Read-Host $Prompt
  if ($null -eq $a) { $a = '' }
  $a = $a.Trim()
  if ($a -eq '') { return $DefaultYes }
  return ($a -match '^[jJyY]')
}

function Get-Wslc {
  # Returns the path of wslc or $null. The WSL installer extends the stored
  # PATH, which only windows opened afterwards see; so this process takes the
  # missing entries over (ssh and code profit too), and the install folder
  # counts as well.
  foreach ($scope in @('Machine', 'User')) {
    foreach ($entry in ("$([Environment]::GetEnvironmentVariable('Path', $scope))" -split ';')) {
      $dir = [Environment]::ExpandEnvironmentVariables($entry).Trim().TrimEnd('\')
      $known = $env:Path -split ';' | ForEach-Object { $_.Trim().TrimEnd('\') }
      if ($dir -and ($known -notcontains $dir)) { $env:Path = "$env:Path;$dir" }
    }
  }
  $cmd = Get-Command wslc -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cmd) { return $cmd.Source }
  foreach ($root in @($env:ProgramW6432, $env:ProgramFiles)) {
    if ($root) {
      $candidate = Join-Path $root 'WSL\wslc.exe'
      if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
  }
  return $null
}

function Get-WslcVersion {
  $v = (Invoke-Wslc version).Out
  if ($v -match '(\d+\.\d+\.\d+)') { return [version]$Matches[1] }
  return [version]'0.0.0'
}

function Get-ContinueCmd {
  # Text of a batch file that starts this script again in a new window, with
  # the same image, branch and action; $null if that is not safe. ASCII only:
  # cmd.exe would misread other characters, so the path uses %LOCALAPPDATA%.
  if ($Image -notmatch '^[A-Za-z0-9._/:@-]+\z' -or $Ref -notmatch '^[A-Za-z0-9._/-]+\z') { return $null }
  $call = '"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NoExit -ExecutionPolicy Bypass -File "%LOCALAPPDATA%\clawbook\' + $ScriptName + '"'
  $call += " -Image $Image"
  if ($Action) {
    $call += " -Action $Action"
    if ($File) {
      # The path lands in a batch file: plain characters only (no %, ^, &
      # or quotes, and ASCII). A trailing backslash would escape the quote.
      if ($File -notmatch '^[A-Za-z0-9 ._:\\/()+~-]+\z') { return $null }
      $call += ' -File "{0}"' -f ($File -replace '(\\+)$', '$1$1')
    }
  }
  if ($Kurs) { $call += " -Kurs $Kurs" }
  if ($Buch -or $BookName -ne $DefaultBook) { $call += " -Buch $BookName" }
  $lines = @('@echo off', 'set CLAWBOOK_NEWWINDOW=1')
  if ($TestMode) { $lines += "set CLAWBOOK_REF=$Ref" }
  return (($lines + $call) -join "`r`n") + "`r`n"
}

function Open-NewWindow {
  # Opens the new window through explorer.exe: a window started from here
  # would inherit the outdated environment of this one. Returns $true if the
  # start went through. Only once, so a persisting problem cannot chain windows.
  if ($env:CLAWBOOK_NEWWINDOW -eq '1' -or $env:CLAWBOOK_NOPAUSE -eq '1') { return $false }
  if (-not (Test-Path -LiteralPath (Join-Path $AppDir $ScriptName))) { return $false }
  $text = Get-ContinueCmd
  if (-not $text) { return $false }
  try {
    $cmd = Join-Path $AppDir 'weiter.cmd'
    [IO.File]::WriteAllText($cmd, $text, [Text.Encoding]::ASCII)
    Start-Process -FilePath 'explorer.exe' -ArgumentList "`"$cmd`""
    Log "Neues Fenster gestartet: $cmd"
    return $true
  } catch {
    Log "Neues Fenster ging nicht: $_"
    return $false
  }
}

function Exit-NewWindow($Reason) {
  Say $Reason 'Yellow'
  if (Open-NewWindow) {
    Say 'Es wird jetzt ein neues PowerShell-Fenster geöffnet. Machen Sie bitte dort weiter; dieses Fenster können Sie danach schließen.' 'Cyan'
    Say 'Erscheint kein neues Fenster, öffnen Sie selbst eines und führen Sie dort den Befehl von der Startseite aus.' 'Yellow'
  } else {
    Say 'Öffnen Sie ein neues PowerShell-Fenster und führen Sie den Befehl von der Startseite dort erneut aus.' 'Yellow'
    Say 'Hilft das nicht, melden Sie sich in Windows ab und wieder an und führen Sie den Befehl erneut aus.' 'Yellow'
    Say 'Bleibt die Meldung, wenden Sie sich an die IT Ihrer Hochschule.' 'Yellow'
  }
  Exit-WithError
}

function Test-Wslc {
  $script:WslcPath = Get-Wslc
  if (-not $WslcPath) {
    $wsl = Get-Command wsl -ErrorAction SilentlyContinue
    $hasWsl = $wsl -and ((Test-NativeOk $wsl.Source @('--version')) -or (Test-NativeOk $wsl.Source @('--status')))
    if (-not $hasWsl) {
      Say 'WSL (Windows-Subsystem für Linux) ist auf diesem Rechner nicht installiert.' 'Yellow'
      Say 'Installieren Sie es in PowerShell mit:  wsl --install' 'Yellow'
      Say 'Dafür braucht man unter Umständen Administrator-Rechte. Haben Sie die nicht, fragen Sie die IT Ihrer Hochschule.' 'Yellow'
      Say 'Starten Sie Windows danach neu und führen Sie den Befehl von der Startseite erneut aus.' 'Yellow'
      Exit-WithError
    }
    Say 'WSL ist installiert, aber zu alt: Das Werkzeug wslc (WSL-Container) fehlt noch.' 'Yellow'
    Update-Wsl
    $script:WslcPath = Get-Wslc
    if (-not $WslcPath) { Exit-NewWindow 'WSL ist aktualisiert, das neue Werkzeug wslc ist in diesem Fenster aber noch nicht sichtbar.' }
  }
  $ver = Get-WslcVersion
  if ($ver -lt $MinWslc) {
    Say "Ihre WSL-Version ist zu alt: wslc $ver, nötig ist mindestens $MinWslc." 'Yellow'
    Update-Wsl
    $script:WslcPath = Get-Wslc
    if (-not $WslcPath) { Exit-NewWindow 'WSL ist aktualisiert, das neue Werkzeug wslc ist in diesem Fenster aber noch nicht sichtbar.' }
    $ver = Get-WslcVersion
    if ($ver -lt $MinWslc) { Exit-NewWindow "WSL ist auch nach dem Update noch zu alt (wslc $ver, nötig ist $MinWslc)." }
  }
  if (-not (Get-Command ssh -ErrorAction SilentlyContinue)) {
    Say 'Hinweis: Der OpenSSH-Client (Befehl ssh) fehlt auf diesem Rechner. Ohne ihn klappen ssh clawbook und VS Code nicht.' 'Yellow'
    Say 'Installieren Sie ihn über Einstellungen → System → Optionale Features → OpenSSH-Client.' 'Yellow'
    Say 'Geht das nicht (fehlende Rechte), fragen Sie die IT Ihrer Hochschule.' 'Yellow'
  }
}

function Update-Wsl {
  # Offers "wsl --update" (works without administrator rights). Returns after
  # the update so the caller checks again; a refusal ends the script.
  if (Read-YesNo 'Jetzt mit „wsl --update“ aktualisieren? Das geht ohne Administrator-Rechte. [J/n]' $true) {
    $wsl = Get-Command wsl -ErrorAction SilentlyContinue
    if (-not $wsl) { Fail 'Der Befehl wsl ist nicht zu finden.' }
    $code = Invoke-Visible $wsl.Source @('--update')
    if ($code -ne 0) {
      Say "wsl --update ist fehlgeschlagen (Code $code). Prüfen Sie die Internetverbindung und versuchen Sie es erneut." 'Yellow'
      Exit-WithError
    }
    return
  }
  Say 'Aktualisieren Sie WSL selbst mit:  wsl --update   (geht ohne Administrator-Rechte)' 'Yellow'
  Say 'Öffnen Sie danach ein neues PowerShell-Fenster und führen Sie den Befehl von der Startseite dort erneut aus.' 'Yellow'
  Exit-WithError
}

function Get-State {
  $vol = (Invoke-Wslc volume inspect $Volume).Code -eq 0
  $c = Invoke-Wslc inspect $Container
  $exists = $c.Code -eq 0 -and $c.Out -match '"Id"'
  $running = $exists -and ($c.Out -match '"Running"\s*:\s*true')
  return @{ Volume = $vol; Exists = $exists; Running = $running; Inspect = $c.Out }
}

function Test-Port($Port) {
  try { $t = New-Object Net.Sockets.TcpClient; $t.Connect('127.0.0.1', $Port); $t.Close(); return $true }
  catch { return $false }
}

function Assert-PortsFree {
  # Called only while our container is not running: an open port then
  # belongs to another program.
  foreach ($port in @($SshPort, $RdpPort)) {
    $busy = $true
    for ($i = 0; $i -lt 3; $i++) {
      if (-not (Test-Port $port)) { $busy = $false; break }
      Start-Sleep -Seconds 2
    }
    if ($busy) {
      $fmt = 'Port {0} ist schon von einem anderen Programm belegt. clawbook braucht die Ports {1} (SSH) und {2} (Remotedesktop). ' +
        'Beenden Sie das andere Programm oder starten Sie Windows neu und versuchen Sie es dann erneut.'
      Fail ($fmt -f $port, $SshPort, $RdpPort)
    }
  }
}

function Wait-Ssh {
  Say 'Warte auf den Container (beim ersten Start bis zu drei Minuten) ...'
  $deadline = (Get-Date).AddMinutes(3)
  while ((Get-Date) -lt $deadline) {
    if (Test-Port $SshPort) {
      # sshd answers; give the init step a moment to finish writing the key.
      for ($i = 0; $i -lt 30; $i++) {
        if ((Invoke-Wslc exec $Container test -s /home/student/.ssh/id_ed25519).Code -eq 0) { Write-Host ''; return }
        Write-Host -NoNewline '.'
        Start-Sleep -Seconds 2
      }
      Write-Host ''
      return
    }
    Write-Host -NoNewline '.'
    Start-Sleep -Seconds 3
  }
  Write-Host ''
  $logs = (Hide-Secret (Invoke-Wslc logs $Container).Out) -split "`n" |
    Where-Object { $_ -notmatch '^[A-Za-z0-9+/=]{30,}$' -and $_ -notmatch 'PRIVATE KEY' } |
    Select-Object -Last 20
  if ($logs) { Write-Host ("Letzte Meldungen des Containers:`n" + ($logs -join "`n")) -ForegroundColor DarkGray }
  Fail $TimeoutHint
}

function Test-ResolvConfBroken([string]$Text) {
  # True if a resolv.conf names 0.0.0.0 as name server: the sign that the
  # WSL VM lost its network after a VPN change.
  return ("$Text" -match '(?m)^\s*nameserver\s+0\.0\.0\.0\s*$')
}

function Test-VmDnsBroken {
  # Looks at /etc/resolv.conf of the WSL container VM after a failed pull:
  # first in the session VM itself, then (if an image is there already) in
  # a helper container. Never fails; unknown counts as not broken.
  try {
    $r = Invoke-Wslc system session run cat /etc/resolv.conf
    if ($r.Out -notmatch 'nameserver' -and (Invoke-Wslc image inspect $HelperImage).Code -eq 0) {
      $r = Invoke-Wslc run --rm $HelperImage cat /etc/resolv.conf
    }
    return (Test-ResolvConfBroken $r.Out)
  } catch { Log ("resolv.conf prüfen: {0}" -f $_.Exception.Message); return $false }
}

function Invoke-Pull($Name) {
  # Registry connections from inside WSL sometimes time out on the first
  # attempt, so try a few times before giving up.
  # The last attempt runs with captured output (dots instead of the
  # progress bar), so the reason for the failure ends up in the log.
  $attempts = 3
  $lastOut = ''
  for ($i = 1; $i -le $attempts; $i++) {
    if ($i -lt $attempts) {
      $code = Invoke-Visible $WslcPath @('pull', $Name)
    } else {
      Say 'Letzter Versuch; die Meldungen von wslc landen dabei im Protokoll ...' 'Yellow'
      $r = Invoke-WslcWithDots pull $Name
      $code = $r.Code
      $lastOut = $r.Out
    }
    if ($code -eq 0) { return }
    if ($i -lt $attempts) {
      Say "Der Download hat nicht geklappt (Versuch $i von $attempts). Ich versuche es in 15 Sekunden erneut ..." 'Yellow'
      Start-Sleep -Seconds 15
    }
  }
  if ($lastOut) {
    $clean = $lastOut -replace '\x1b\[[0-9;?]*[A-Za-z]', ''
    $tail = ($clean -split '[\r\n]+' | Where-Object { $_.Trim() } | Select-Object -Last 5) -join "`n"
    Write-Host ("Meldung von wslc:`n" + $tail) -ForegroundColor DarkGray
  }
  if (Test-VmDnsBroken) {
    Say 'Erkannt: Die WSL-Umgebung hat gerade keine Namensauflösung (nameserver 0.0.0.0). Das passiert nach einem VPN-Wechsel, zum Beispiel mit WireGuard.' 'Yellow'
    Say 'Abhilfe: Trennen Sie das VPN und prüfen Sie seine Konfiguration (Sperre für Verkehr außerhalb des Tunnels). Hilft das nicht, starten Sie Windows neu und versuchen Sie es erneut.' 'Yellow'
  }
  Say 'Mögliche Ursachen: keine Internetverbindung, ein aktives VPN, ein Proxy oder eine Firewall der Hochschule.' 'Yellow'
  Say 'Prüfen können Sie die Verbindung mit:  curl.exe -sI https://ghcr.io/v2/   (kommt eine Antwort wie „HTTP/1.1 401“ oder „405“, ist ghcr.io erreichbar).' 'Yellow'
  Say 'Für den ersten Download brauchen Sie eine stabile Verbindung – WLAN im Zug oder ein Handy-Hotspot reichen oft nicht.' 'Yellow'
  Fail "Das Image $Name ließ sich nicht laden. Prüfen Sie die Internetverbindung und versuchen Sie es dann erneut."
}

function Ensure-HelperImage {
  # Small image for tar/du in backups; loaded early so a backup later does
  # not suddenly need the internet.
  if ((Invoke-Wslc image inspect $HelperImage).Code -ne 0) {
    Say "Lade das kleine Hilfs-Image $HelperImage (für Sicherungen, nur beim ersten Mal) ..." 'Cyan'
    Invoke-Pull $HelperImage
  }
}

function Ensure-Image {
  if ((Invoke-Wslc image inspect $Image).Code -ne 0) {
    Say 'Lade das Image (einige GB, nur beim ersten Mal). Das kann 5 bis 20 Minuten dauern – bitte nicht abbrechen und das Fenster offen lassen.' 'Cyan'
    Say "Image: $Image" 'Cyan'
    Invoke-Pull $Image
  }
  Ensure-HelperImage
}

function Ensure-Volume($FailHint = '') {
  if ((Invoke-Wslc volume inspect $Volume).Code -ne 0) {
    Say "Lege das Home-Volume $Volume an ..."
    $r = Invoke-Wslc volume create --driver vhd -o "SizeBytes=$VolumeBytes" $Volume
    if ($r.Code -ne 0) { Fail "Das Home-Volume ließ sich nicht anlegen.$FailHint" }
  }
}

function Get-RunArguments([string]$UseImage, [bool]$WithHostName) {
  # Arguments of "wslc run" for the container. The fixed host name keeps
  # lock files in the home (e.g. of Chromium) valid when the container is
  # created anew: without it every new container gets another host name
  # and such locks look like those of a foreign computer.
  $list = @('run', '-d', '--name', $Container)
  if ($WithHostName) { $list += @('--hostname', $Container) }
  $list += @(
    '-p', "127.0.0.1:${SshPort}:22", '-p', "127.0.0.1:${RdpPort}:3389",
    '-v', "${Volume}:/home/student", '-v', "${ExchangeDir}:/home/student/austausch",
    '-e', "CLAWBOOK_SSH_PORT=$SshPort", '-e', "CLAWBOOK_RDP_PORT=$RdpPort",
    '-e', 'CLAWBOOK_SAMBA=0', '-e', 'CLAWBOOK_RUNTIME=wslc', '-e', "CLAWBOOK_BUCH=$BookName",
    $UseImage)
  return $list
}

function New-Container([string]$UseImage = '') {
  # $UseImage: another image than the wanted one (a container that is only
  # created anew keeps the image it had).
  if (-not $UseImage -or $UseImage -eq $Image) { $UseImage = $Image; Ensure-Image }
  else { Ensure-HelperImage }
  Ensure-Volume
  $runArgs = @(Get-RunArguments $UseImage $FixedHostName)
  $r = Invoke-Wslc @runArgs
  if ($r.Code -ne 0 -and $FixedHostName -and $r.Out -match '(?i)hostname') {
    # A wslc that does not know --hostname: go on without it.
    Log 'wslc run kennt --hostname nicht; neuer Versuch ohne festen Rechnernamen'
    $null = Invoke-Wslc rm -f $Container
    $runArgs = @(Get-RunArguments $UseImage $false)
    $r = Invoke-Wslc @runArgs
  }
  if ($r.Code -ne 0) { Fail "Der Container ließ sich nicht anlegen:`n$($r.Out)" }
  # Remember the exchange folder this container is bound to.
  $script:ExchangeRecorded = $ExchangeDir
  if (-not (Save-Book (Get-ActiveBook))) { Log 'buch.json ließ sich nicht schreiben' }
}

function Get-KeepImage($State) {
  # Image for a container that is only created anew: the one it has, if
  # its name is readable and the image still there; else the wanted image.
  $used = Get-UsedImage $State.Inspect
  if ((ConvertTo-ImageKey $used) -and (Invoke-Wslc image inspect $used).Code -eq 0) { return $used }
  return $Image
}

function Start-Clawbook([switch]$NoBox, [string]$UseImage = '') {
  # -NoBox: without the closing box (the caller goes on). $UseImage: image
  # for a container that has to be created here (default: the wanted one).
  $s = Get-State
  if ($s.Exists -and (Test-RecreateNeeded $ExchangeRecorded $ExchangeDir $s.Inspect (Get-LegacyExchange))) {
    Say "Der Austauschordner liegt jetzt in $ExchangeDir. Der Container wird dafür einmal neu angelegt; Ihr Home bleibt erhalten." 'Cyan'
    if (-not $UseImage) { $UseImage = Get-KeepImage $s }
    if ($s.Running) { Save-Stand }
    Stop-Clawbook
    Remove-ClawbookContainer
    $s = Get-State
  }
  if ($s.Running) { Say 'Der Container läuft bereits.' }
  elseif ($s.Exists) {
    Assert-PortsFree
    Say 'Starte den Container ...'
    $r = Invoke-Wslc start $Container
    if ($r.Code -ne 0) { Fail "Der Container ließ sich nicht starten:`n$($r.Out)" }
  } else {
    Assert-PortsFree
    Say 'Lege den Container an ...'
    New-Container $UseImage
  }
  Wait-Ssh
  Set-Ssh
  if (-not $NoBox) { Show-Connect }
}

function Stop-Clawbook {
  $s = Get-State
  if ($s.Running) { Say 'Halte den Container an ...'; $null = Invoke-Wslc stop $Container }
}

function Remove-ClawbookContainer {
  $s = Get-State
  if ($s.Exists) { $null = Invoke-Wslc rm -f $Container }
}

function Update-Ssh {
  # Menu [5] and -Action ssh: needs a running container.
  if (-not (Get-State).Running) {
    Say 'Der Container läuft nicht – ich starte ihn zuerst.' 'Yellow'
    Start-Clawbook
  } else {
    Set-Ssh
  }
}

# --- Books -------------------------------------------------------------------
function Test-ReservedBookName([string]$Name) {
  # Names no book other than "standard" may have: the folders of the layout
  # before there were books (the exchange folder is writable from inside
  # the container, so a buch.json there must never count), the home volume
  # of "standard" (clawbook-home) and Windows device names.
  return ((@('austausch', 'sicherungen', 'home', 'con', 'prn', 'aux', 'nul') -contains $Name) -or $Name -match '^(com|lpt)[0-9]\z')
}

function Test-BookName([string]$Name, [string[]]$Existing = @()) {
  # '' if $Name can be the name of a new book, otherwise the reason (shown
  # to the user). The name becomes part of a folder, a container, a volume
  # and an SSH host.
  if ($Name -cnotmatch $BookNamePattern) {
    return 'Der Name darf nur Kleinbuchstaben, Ziffern und Bindestriche enthalten, höchstens 24 Zeichen, und muss mit Buchstabe oder Ziffer beginnen und enden.'
  }
  if ((Test-ReservedBookName $Name) -or $Name -eq $DefaultBook) { return ('Der Name „{0}“ ist vergeben oder reserviert.' -f $Name) }
  if (@($Existing) -contains $Name) { return ('Ein Buch „{0}“ gibt es schon.' -f $Name) }
  return ''
}

function Get-BookProfile([string]$Name, [int]$Ssh = 0, [int]$Rdp = 0) {
  # Description of a book. "standard" has the names of an installation
  # from before there were books; every other book carries its name in
  # container, volume and SSH host.
  if ($Name -eq $DefaultBook) {
    return @{
      Name = $Name; Container = 'clawbook'; Volume = 'clawbook-home'; SshHost = 'clawbook'
      SshPort = $(if ($Ssh) { $Ssh } else { $DefaultSshPort }); RdpPort = $(if ($Rdp) { $Rdp } else { $DefaultRdpPort }); Exchange = ''
    }
  }
  return @{
    Name = $Name; Container = "clawbook-$Name"; Volume = "clawbook-home-$Name"; SshHost = "clawbook-$Name"
    SshPort = $Ssh; RdpPort = $Rdp; Exchange = ''
  }
}

function ConvertTo-BookJson($Book) {
  # Text of buch.json. "austausch" is the exchange folder the container
  # was created with ('' while there is none).
  $o = [ordered]@{
    format    = 1
    name      = "$($Book.Name)"
    container = "$($Book.Container)"
    volume    = "$($Book.Volume)"
    sshPort   = [int]$Book.SshPort
    rdpPort   = [int]$Book.RdpPort
    sshHost   = "$($Book.SshHost)"
    austausch = "$($Book.Exchange)"
  }
  return (ConvertTo-Json -InputObject $o -Depth 3)
}

function ConvertFrom-BookJson([string]$Text, [string]$Folder) {
  # Parses and checks a buch.json; $Folder is the name of the folder it
  # lies in. Returns the book or $null. Container, volume and SSH host
  # follow from the name and must say exactly that: they end up on command
  # lines, in ~/.ssh/config and as a file name in ~/.ssh, so a file cannot
  # point a book at something else. Only the ports are free.
  try { $d = "$Text".TrimStart([char]0xFEFF) | ConvertFrom-Json } catch { return $null }
  if (-not $d -or "$($d.format)" -ne '1') { return $null }
  $name = "$($d.name)"
  if ($name -cnotmatch $BookNamePattern -or $name -ne $Folder) { return $null }
  if (Test-ReservedBookName $name) { return $null }
  $must = Get-BookProfile $name
  if ("$($d.container)" -cne $must.Container -or "$($d.volume)" -cne $must.Volume -or "$($d.sshHost)" -cne $must.SshHost) { return $null }
  $ports = @()
  foreach ($v in @($d.sshPort, $d.rdpPort)) {
    if ("$v" -notmatch '^\d{1,5}\z' -or [int]"$v" -lt 1024 -or [int]"$v" -gt 65535) { return $null }
    $ports += [int]"$v"
  }
  if ($ports[0] -eq $ports[1]) { return $null }
  return @{
    Name = $name; Container = "$($d.container)"; Volume = "$($d.volume)"; SshHost = "$($d.sshHost)"
    SshPort = $ports[0]; RdpPort = $ports[1]; Exchange = "$($d.austausch)"
  }
}

function Get-FreePort([int]$First, [int[]]$Taken, [scriptblock]$IsBusy) {
  # First port from $First on that no book has and that is not in use
  # ($IsBusy gets the port); 0 if none of the next 200 fits.
  for ($p = $First; $p -lt $First + 200 -and $p -le 65535; $p++) {
    if (@($Taken) -contains $p) { continue }
    if (& $IsBusy $p) { continue }
    return $p
  }
  return 0
}

function Get-BackupFileName([string]$Book, [string]$Stamp) {
  # home-<time>.tar for the book "standard" (as before there were books),
  # home-<book>-<time>.tar otherwise.
  if ($Book -eq $DefaultBook -or -not $Book) { return "home-$Stamp.tar" }
  return "home-$Book-$Stamp.tar"
}

function Resolve-BookFolder([bool]$NewExists, [bool]$LegacyExists) {
  # Which folder the book "standard" uses: the one in the book folder as
  # soon as it exists, the former one while only that exists.
  if (-not $NewExists -and $LegacyExists) { return 'legacy' }
  return 'new'
}

function Get-MigrationPlan([string]$Book, [bool]$LegacyExchange, [bool]$LegacyBackup, [string]$ForAction, [bool]$Interactive) {
  # Whether the move of the former folders into the book "standard" is
  # offered now: only for that book, only while a former folder exists,
  # only where the user expects questions (menu, -Action start).
  $due = ($Book -eq $DefaultBook) -and ($LegacyExchange -or $LegacyBackup)
  $offer = $due -and $Interactive -and (@('', 'start') -contains $ForAction)
  return @{ Offer = [bool]$offer; Exchange = [bool]($offer -and $LegacyExchange); Backup = [bool]($offer -and $LegacyBackup) }
}

function Test-SamePath([string]$A, [string]$B) {
  return ("$A".TrimEnd('\', '/')).Equals("$B".TrimEnd('\', '/'), [StringComparison]::OrdinalIgnoreCase)
}

function Test-InspectHasPath([string]$Inspect, [string]$Path) {
  # True if the output of "wslc inspect" names the Windows folder $Path
  # itself (not a folder below it), plain or with JSON-escaped backslashes.
  if (-not $Inspect -or -not $Path) { return $false }
  $p = "$Path".TrimEnd('\', '/')
  foreach ($v in @($p, $p.Replace('\', '\\'))) {
    if ([regex]::IsMatch($Inspect, [regex]::Escape($v) + '(?![\w\\/.-])', 'IgnoreCase')) { return $true }
  }
  return $false
}

function Test-RecreateNeeded([string]$Recorded, [string]$Current, [string]$Inspect, [string]$Legacy) {
  # True if an existing container is bound to another exchange folder than
  # the current one: the recorded folder differs, or the container still
  # names the former folder ($Legacy, '' for books that never had one).
  if ($Recorded -and -not (Test-SamePath $Recorded $Current)) { return $true }
  if ($Legacy -and -not (Test-SamePath $Legacy $Current) -and (Test-InspectHasPath $Inspect $Legacy)) { return $true }
  return $false
}

function Get-SshMarks([string]$HostName) {
  # Marker lines around the block of a book in ~/.ssh/config.
  return @{
    Begin = "# >>> $HostName (verwaltet von clawbook.ps1 - nicht von Hand aendern)"
    End   = "# <<< $HostName"
  }
}

function Get-SshBlock([string]$HostName, [int]$Port) {
  # The block of a book for ~/.ssh/config, marker lines included.
  $m = Get-SshMarks $HostName
  return (@(
      $m.Begin,
      "Host $HostName",
      '  HostName 127.0.0.1',
      "  Port $Port",
      '  User student',
      "  IdentityFile ~/.ssh/$HostName",
      '  IdentitiesOnly yes',
      '  StrictHostKeyChecking accept-new',
      "  UserKnownHostsFile ~/.ssh/known_hosts_$HostName",
      $m.End
    ) -join "`n")
}

function Get-ConfigBlockPattern([string]$Begin, [string]$End) {
  # The end marker of "clawbook" is the start of that of "clawbook-x": it
  # only counts where the name ends.
  return '(?s)' + [regex]::Escape($Begin) + '.*?' + [regex]::Escape($End) + '(?![\w.-])'
}

function Set-ConfigBlock([string]$Text, [string]$Begin, [string]$End, [string]$Block) {
  # Replaces the block between the marker lines, or appends it; the rest
  # of the text stays as it is.
  $rx = [regex]::new((Get-ConfigBlockPattern $Begin $End))
  # In a replacement text "$" is special; doubled it stands for itself.
  if ($rx.IsMatch("$Text")) { return $rx.Replace("$Text", $Block.Replace('$', '$$'), 1) }
  return ("$Text".TrimEnd() + "`n`n" + $Block + "`n").TrimStart()
}

function Remove-ConfigBlock([string]$Text, [string]$Begin, [string]$End) {
  # Removes the block between the marker lines with the blank lines before it.
  $pattern = '(?:\r?\n)*' + (Get-ConfigBlockPattern $Begin $End) + '[ \t]*'
  $new = ([regex]::new($pattern)).Replace("$Text", '', 1)
  if ($new -eq "$Text") { return "$Text" }
  $new = $new.TrimStart("`r", "`n")
  if ($new.Trim() -eq '') { return '' }
  return $new
}

function Get-BookFile([string]$Name) { return (Join-Path (Join-Path $UserDir $Name) $BookFileName) }

function Read-Book([string]$Name) {
  # The book from its buch.json; $null if there is none or it is unreadable.
  $bookFile = Get-BookFile $Name
  if (-not (Test-Path -LiteralPath $bookFile -PathType Leaf)) { return $null }
  try { return (ConvertFrom-BookJson ([IO.File]::ReadAllText($bookFile)) $Name) }
  catch { Log ("{0}: {1}" -f $bookFile, $_.Exception.Message); return $null }
}

function Save-Book($Book) {
  # Writes buch.json of the book; never leaves a half-written file.
  $bookFile = Get-BookFile $Book.Name
  $tmp = "$bookFile.$PID.tmp"
  try {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $bookFile) | Out-Null
    [IO.File]::WriteAllText($tmp, (ConvertTo-BookJson $Book) + "`r`n", $Utf8NoBom)
    Move-Item -Force -LiteralPath $tmp -Destination $bookFile
    return $true
  } catch {
    Remove-Item -Force -LiteralPath $tmp -ErrorAction SilentlyContinue
    Log ("{0} schreiben: {1}" -f $bookFile, $_.Exception.Message)
    return $false
  }
}

function Get-ActiveBook {
  return @{
    Name = $BookName; Container = $Container; Volume = $Volume; SshHost = $SshHost
    SshPort = $SshPort; RdpPort = $RdpPort; Exchange = $ExchangeRecorded
  }
}

function Get-Books {
  # All books (folders with a readable buch.json), "standard" first.
  $list = @()
  foreach ($d in @(Get-ChildItem -LiteralPath $UserDir -Directory -ErrorAction SilentlyContinue)) {
    if ($d.Name -cnotmatch $BookNamePattern -or (Test-ReservedBookName $d.Name)) { continue }
    if (-not (Test-Path -LiteralPath (Get-BookFile $d.Name))) { continue }
    $b = Read-Book $d.Name
    if ($b) { $list += $b }
    else { Log "Buch $($d.Name): $BookFileName nicht lesbar, übersprungen" }
  }
  return @($list | Sort-Object @{ Expression = { $_.Name -ne $DefaultBook } }, @{ Expression = { $_.Name } })
}

function Initialize-Books {
  # Makes sure the book "standard" exists. An installation from before
  # there were books becomes that book as it is: same container, volume,
  # ports and SSH host.
  if (Read-Book $DefaultBook) { return }
  if (Test-Path -LiteralPath (Get-BookFile $DefaultBook)) {
    Say ('Hinweis: Der Steckbrief des Buchs „{0}“ war nicht lesbar und wurde neu geschrieben.' -f $DefaultBook) 'Yellow'
  }
  if (-not (Save-Book (Get-BookProfile $DefaultBook))) {
    Fail "Der Ordner $(Join-Path $UserDir $DefaultBook) ließ sich nicht anlegen."
  }
}

function Get-LegacyExchange {
  # The former exchange folder; only the book "standard" has one.
  if ($BookName -eq $DefaultBook) { return $LegacyExchangeDir }
  return ''
}

function Test-FolderInUse([string]$New, [string]$Legacy) {
  # Whether the folder in the book counts as there: it exists, and it is
  # not just an empty one next to a former folder that holds the content.
  if (-not (Test-Path -LiteralPath $New -PathType Container)) { return $false }
  if (@(Get-ChildItem -Force -LiteralPath $New).Count -gt 0) { return $true }
  return (-not ((Test-Path -LiteralPath $Legacy -PathType Container) -and @(Get-ChildItem -Force -LiteralPath $Legacy).Count -gt 0))
}

function Set-BookFolders {
  # Exchange and backup folder of the active book. The book "standard"
  # uses its former folders until they have moved.
  $newExchange = Join-Path $BookDir 'austausch'
  $newBackup = Join-Path $BookDir 'sicherungen'
  $script:ExchangeDir = $newExchange
  $script:BackupDir = $newBackup
  if ($BookName -eq $DefaultBook) {
    if ((Resolve-BookFolder (Test-FolderInUse $newExchange $LegacyExchangeDir) (Test-Path -LiteralPath $LegacyExchangeDir)) -eq 'legacy') { $script:ExchangeDir = $LegacyExchangeDir }
    if ((Resolve-BookFolder (Test-FolderInUse $newBackup $LegacyBackupDir) (Test-Path -LiteralPath $LegacyBackupDir)) -eq 'legacy') { $script:BackupDir = $LegacyBackupDir }
  }
  foreach ($d in @($script:ExchangeDir, $script:BackupDir)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
}

function Set-ActiveBook($Book) {
  # Makes $Book the book all further steps work on.
  $marks = Get-SshMarks $Book.SshHost
  $script:BookName = "$($Book.Name)"
  $script:Container = "$($Book.Container)"
  $script:Volume = "$($Book.Volume)"
  $script:SshPort = [int]$Book.SshPort
  $script:RdpPort = [int]$Book.RdpPort
  $script:SshHost = "$($Book.SshHost)"
  $script:BookDir = Join-Path $UserDir $script:BookName
  $script:KeyFile = Join-Path $SshDir $script:SshHost
  $script:KnownHosts = Join-Path $SshDir "known_hosts_$($script:SshHost)"
  $script:MarkBegin = $marks.Begin
  $script:MarkEnd = $marks.End
  $script:ExchangeRecorded = "$($Book.Exchange)"
  # A container of the book "standard" without a record was created
  # before there were books, so with the former folder.
  if (-not $script:ExchangeRecorded -and $script:BookName -eq $DefaultBook) { $script:ExchangeRecorded = $LegacyExchangeDir }
  Set-BookFolders
  # What was found out about another book does not hold for this one.
  $script:RestoreWaited = $false
  $script:PacksSynced = $false
  $script:OldImageHinted = $false
  try { [IO.File]::WriteAllText($LastBookFile, "$($script:BookName)`r`n", $Utf8NoBom) } catch { Log ("buch.txt: {0}" -f $_.Exception.Message) }
  Log ("Buch '{0}': Container {1}, Volume {2}, SSH {3} Port {4}, RDP {5}, Austausch {6}" -f $script:BookName, $script:Container, $script:Volume, $script:SshHost, $script:SshPort, $script:RdpPort, $script:ExchangeDir)
}

function Get-LastBook {
  # Name of the book used last, '' if unknown.
  try {
    if (Test-Path -LiteralPath $LastBookFile) {
      $n = ([IO.File]::ReadAllText($LastBookFile)).Trim()
      if ($n -cmatch $BookNamePattern) { return $n }
    }
  } catch { $null = $_ }
  return ''
}

function Test-SeveralBooks {
  # True as soon as books show: more than one, or another than "standard".
  return ($BookName -ne $DefaultBook -or @(Get-Books).Count -gt 1)
}

function Test-Interactive {
  if ($env:CLAWBOOK_NOPAUSE -eq '1') { return $false }
  try { return (-not [Console]::IsInputRedirected) } catch { return $true }
}

function New-Book {
  # Asks for a name and creates the book (folder and buch.json; container
  # and home follow with "neu einrichten" or an import). Returns the book,
  # $null if the user gives up.
  $books = @(Get-Books)
  Say 'Ein Buch ist ein eigenständiges clawbook: eigener Container, eigenes Home, eigener Austauschordner, eigene Sicherungen. Die VSCodePacks gelten für alle Bücher.' 'Cyan'
  $name = ''
  while ($true) {
    $a = Read-Host 'Name des neuen Buchs (Kleinbuchstaben, Ziffern, Bindestrich; leer = abbrechen)'
    $name = "$a".Trim().ToLowerInvariant()
    if ($name -eq '') { Say 'Abgebrochen.'; return $null }
    $why = Test-BookName $name @($books | ForEach-Object { $_.Name })
    if (-not $why -and (Test-Path -LiteralPath (Join-Path $UserDir $name))) { $why = "Den Ordner $(Join-Path $UserDir $name) gibt es schon. Wählen Sie einen anderen Namen oder löschen Sie den Ordner." }
    if (-not $why) { break }
    Say $why 'Yellow'
  }
  $taken = @($books | ForEach-Object { $_.SshPort; $_.RdpPort }) + @($DefaultSshPort, $DefaultRdpPort)
  $ssh = Get-FreePort ($DefaultSshPort + 1) $taken { param($p) Test-Port $p }
  $rdp = Get-FreePort ($DefaultRdpPort + 1) ($taken + $ssh) { param($p) Test-Port $p }
  if (-not $ssh -or -not $rdp) { Say 'Es ließen sich keine freien Ports für das neue Buch finden.' 'Yellow'; return $null }
  $new = Get-BookProfile $name $ssh $rdp
  if (-not (Save-Book $new)) { Say "Der Ordner $(Join-Path $UserDir $name) ließ sich nicht anlegen. Einzelheiten stehen im Protokoll." 'Yellow'; return $null }
  Say ('Buch „{0}“ angelegt: Ordner {1}, SSH-Host {2} (Port {3}), Remotedesktop-Port {4}.' -f $name, (Join-Path $UserDir $name), $new.SshHost, $ssh, $rdp) 'Green'
  return $new
}

function Select-Book([switch]$AtStart) {
  # The question for the book: at the start (as soon as there are several)
  # and in menu [13]. Returns the chosen or newly created book, $null for
  # "zurück" or a creation given up.
  while ($true) {
    $books = @(Get-Books)
    $wanted = if ($AtStart) { Get-LastBook } else { $BookName }
    $def = 1
    Write-Host ''
    Say $(if ($AtStart) { 'Welches Buch möchten Sie öffnen?' } else { 'Zu welchem Buch möchten Sie wechseln?' }) 'Cyan'
    for ($i = 0; $i -lt $books.Count; $i++) {
      $note = if (-not $AtStart -and $books[$i].Name -eq $BookName) { ' – aktiv' } else { '' }
      Say ("  [{0}] {1} (ssh {2}, Port {3}){4}" -f ($i + 1), $books[$i].Name, $books[$i].SshHost, $books[$i].SshPort, $note)
      if ($books[$i].Name -eq $wanted) { $def = $i + 1 }
    }
    $newNo = $books.Count + 1
    Say "  [$newNo] neues Buch anlegen"
    if (-not $AtStart) { Say '  [0] zurück' }
    $a = "$(Read-Host "Auswahl [$def]")".Trim()
    if ($a -eq '') { $a = "$def" }
    if ($a -eq '0' -and -not $AtStart) { return $null }
    if ($a -eq "$newNo") {
      $new = New-Book
      if ($new) { return $new }
      if (-not $AtStart) { return $null }
      continue
    }
    if ($a -match '^\d{1,3}\z' -and [int]$a -ge 1 -and [int]$a -le $books.Count) { return $books[[int]$a - 1] }
    Say 'Bitte eine Zahl aus der Liste eingeben.' 'Yellow'
  }
}

function Select-StartBook {
  # The book this run works on: -Buch, else the only one, else the user's
  # choice (without a console: the one used last).
  $books = @(Get-Books)
  if ($Buch) {
    $hit = @($books | Where-Object { $_.Name -eq $Buch })
    if ($hit.Count -eq 0) { Fail ('Das Buch „{0}“ gibt es nicht. Vorhanden: {1}' -f $Buch, (($books | ForEach-Object { $_.Name }) -join ', ')) }
    return $hit[0]
  }
  if ($books.Count -le 1) { return $books[0] }
  if (-not (Test-Interactive)) {
    $last = Get-LastBook
    $hit = @($books | Where-Object { $_.Name -eq $last })
    if ($hit.Count -gt 0) { return $hit[0] }
    return $books[0]
  }
  return (Select-Book -AtStart)
}

function Switch-Book {
  # Menu [13]. Returns $true if another book is active afterwards.
  $chosen = Select-Book
  if (-not $chosen -or $chosen.Name -eq $BookName) { return $false }
  Set-ActiveBook $chosen
  Say "Aktives Buch: $BookName" 'Green'
  return $true
}

function Move-BookFolder([string]$Source, [string]$Target) {
  # Moves a folder to its place in the book. Returns @{ Done; Error }:
  # Done if $Source is gone afterwards. A folder moves as a whole (one
  # rename: complete or not at all). Only if the target already has
  # content the entries move one by one; entries whose name is taken stay.
  if (-not (Test-Path -LiteralPath $Source -PathType Container)) { return @{ Done = $true; Error = '' } }
  try {
    if ((Test-Path -LiteralPath $Target -PathType Container) -and @(Get-ChildItem -Force -LiteralPath $Target).Count -eq 0) {
      Remove-Item -Force -LiteralPath $Target
    }
    if (-not (Test-Path -LiteralPath $Target)) {
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Target) | Out-Null
      [IO.Directory]::Move($Source, $Target)
      return @{ Done = $true; Error = '' }
    }
    foreach ($e in @(Get-ChildItem -Force -LiteralPath $Source)) {
      $to = Join-Path $Target $e.Name
      if (Test-Path -LiteralPath $to) { continue }
      if ($e.PSIsContainer) { [IO.Directory]::Move($e.FullName, $to) } else { [IO.File]::Move($e.FullName, $to) }
    }
    if (@(Get-ChildItem -Force -LiteralPath $Source).Count -eq 0) {
      Remove-Item -Force -LiteralPath $Source
      return @{ Done = $true; Error = '' }
    }
    return @{ Done = $false; Error = 'clash' }
  } catch {
    return @{ Done = $false; Error = "$($_.Exception.Message)" }
  }
}

function Remove-EmptyLegacyFolders {
  # A former folder that is empty while its successor exists (an older
  # version of this script creates it again) just goes.
  foreach ($pair in @(@($LegacyExchangeDir, 'austausch'), @($LegacyBackupDir, 'sicherungen'))) {
    $old = $pair[0]
    $new = Join-Path (Join-Path $UserDir $DefaultBook) $pair[1]
    try {
      if ((Test-Path -LiteralPath $old -PathType Container) -and (Test-Path -LiteralPath $new -PathType Container) -and
        @(Get-ChildItem -Force -LiteralPath $old).Count -eq 0) {
        Remove-Item -Force -LiteralPath $old
        Log "Leerer früherer Ordner entfernt: $old"
      }
    } catch { Log ("{0} entfernen: {1}" -f $old, $_.Exception.Message) }
  }
}

function Show-MoveResult([string]$Label, [string]$Source, [string]$Target, $Result) {
  if ($Result.Done) { Say ('Der Ordner „{0}“ liegt jetzt in {1}.' -f $Label, $Target) 'Green'; return }
  Log ("Umzug {0}: {1}" -f $Source, $Result.Error)
  if ($Result.Error -eq 'clash') {
    Say ('Der Ordner „{0}“ ist nur zum Teil umgezogen: In {1} sind Einträge geblieben, die es in {2} schon gibt. Nichts ist verloren; räumen Sie {1} von Hand auf, dann endet auch diese Frage.' -f $Label, $Source, $Target) 'Yellow'
  } elseif (Test-Path -LiteralPath $Target) {
    Say ('Der Ordner „{0}“ ist nur zum Teil umgezogen: Ein Eintrag in {1} ließ sich nicht verschieben (ist eine Datei geöffnet?). Nichts ist verloren; beim nächsten Start fragt das Skript erneut.' -f $Label, $Source) 'Yellow'
  } else {
    Say "Der Ordner $Source ließ sich nicht verschieben (ist dort noch eine Datei geöffnet?). Er bleibt, wo er ist, und wird weiter benutzt; nichts ist verloren. Beim nächsten Start fragt das Skript erneut." 'Yellow'
  }
}

function Invoke-BookMigration {
  # An installation from before there were books keeps its exchange folder
  # and its backups directly in %USERPROFILE%\clawbook. They move into the
  # folder of the book "standard". The exchange folder is a bind mount of
  # the container, so the container is created anew afterwards (the home
  # volume stays). Every step can be repeated: a folder moves as a whole
  # or stays, and until it has moved the script goes on using it.
  if ($BookName -ne $DefaultBook) { return }
  Remove-EmptyLegacyFolders
  $plan = Get-MigrationPlan $BookName (Test-Path -LiteralPath $LegacyExchangeDir) (Test-Path -LiteralPath $LegacyBackupDir) $Action (Test-Interactive)
  if (-not $plan.Offer) { Set-BookFolders; return }
  Write-Host ''
  Say 'Neu: clawbook kann mehrere Bücher (eigenständige clawbooks) auf einem Rechner führen. Ihr bisheriges clawbook ist das Buch „standard“ und behält alle Namen.' 'Cyan'
  Say ('Dafür ziehen die Ordner „austausch“ und „sicherungen“ einmalig nach {0} um.' -f $BookDir) 'Cyan'
  if ($plan.Exchange) { Say 'Der Container wird dabei einmal neu angelegt; Ihr Home bleibt erhalten. Laufende Programme im Container werden beendet.' 'Yellow' }
  $question = 'Jetzt umziehen? [J/n]'
  if ($script:TestMode) {
    # The normal version on this computer may be older and not know books.
    Say 'Testmodus: Der Umzug gilt auch für die normale Fassung. Ist sie älter, findet sie Austauschordner und Sicherungen danach nicht mehr, bis auch sie Bücher kennt.' 'Yellow'
    $question = 'Jetzt umziehen? [j/N]'
  }
  if (-not (Read-YesNo $question (-not $script:TestMode))) {
    Say 'Nicht umgezogen; alles bleibt am bisherigen Ort. Die Frage kommt beim nächsten Start wieder.'
    return
  }
  if ($plan.Backup) {
    $to = Join-Path $BookDir 'sicherungen'
    Show-MoveResult 'sicherungen' $LegacyBackupDir $to (Move-BookFolder $LegacyBackupDir $to)
  }
  $s = Get-State
  $keep = ''
  if ($plan.Exchange) {
    if ($s.Exists) {
      $keep = Get-KeepImage $s
      if ($s.Running) { Save-Stand }
      Stop-Clawbook
    }
    $to = Join-Path $BookDir 'austausch'
    $moved = Move-BookFolder $LegacyExchangeDir $to
    if (-not $moved.Done -and $s.Exists -and -not (Test-Path -LiteralPath $to)) {
      # The stopped container may still hold the folder: remove it (it is
      # created anew below in any case) and try once more.
      Log ("Umzug austausch, erster Versuch: {0}" -f $moved.Error)
      Remove-ClawbookContainer
      $moved = Move-BookFolder $LegacyExchangeDir $to
    }
    Show-MoveResult 'austausch' $LegacyExchangeDir $to $moved
  }
  Set-BookFolders
  # Creates the container anew where its exchange folder changed (or it
  # was removed above), and starts it again.
  if ($plan.Exchange -and $s.Exists) { Start-Clawbook -NoBox -UseImage $keep }
}

function Remove-SshEntry {
  # Removes what Set-Ssh created for the active book: the block in
  # ~/.ssh/config, the key and the known-hosts file.
  try {
    if (Test-Path -LiteralPath $SshConfig) {
      $text = [IO.File]::ReadAllText($SshConfig)
      $new = Remove-ConfigBlock $text $MarkBegin $MarkEnd
      if ($new -ne $text) { [IO.File]::WriteAllText($SshConfig, $new) }
    }
    if (Test-Path -LiteralPath $KeyFile) {
      $null = Set-KeyFileAccess $KeyFile '(F)' $false
      Remove-Item -Force -LiteralPath $KeyFile
    }
    if (Test-Path -LiteralPath $KnownHosts) { Remove-Item -Force -LiteralPath $KnownHosts }
  } catch {
    Log ("SSH-Eintrag entfernen: {0}" -f $_.Exception.Message)
    Say ('Hinweis: Der SSH-Eintrag „{0}“ ließ sich nicht ganz entfernen ({1}, {2}).' -f $SshHost, $SshConfig, $KeyFile) 'Yellow'
  }
}

function Get-StandardBackupDir {
  # Backup folder of the book "standard" (its former one until it has moved).
  $new = Join-Path (Join-Path $UserDir $DefaultBook) 'sicherungen'
  if ((Resolve-BookFolder (Test-FolderInUse $new $LegacyBackupDir) (Test-Path -LiteralPath $LegacyBackupDir)) -eq 'legacy') { return $LegacyBackupDir }
  return $new
}

function Remove-ActiveBook {
  # Menu [14]: throws the active book away - container, home volume, SSH
  # entry, entry in tmux-helper and its folder - after a confirmation and
  # the offer of a backup. The book "standard" always stays. Returns $true
  # if the book is gone ("standard" is active then).
  if ($BookName -eq $DefaultBook) {
    Say 'Das Buch „standard“ lässt sich nicht wegwerfen. Mit [8] setzen Sie es zurück.' 'Yellow'
    return $false
  }
  $gone = $BookName
  $s = Get-State
  Say ('Wegwerfen löscht das Buch „{0}“ ganz: Container, Home, SSH-Eintrag und den Ordner {1} mit Austauschordner und Sicherungen.' -f $gone, $BookDir) 'Yellow'
  $inExchange = @(Get-ChildItem -Force -LiteralPath $ExchangeDir -ErrorAction SilentlyContinue).Count
  $inBackup = @(Get-ChildItem -Force -LiteralPath $BackupDir -ErrorAction SilentlyContinue).Count
  if ($inExchange -gt 0) { Say "Im Austauschordner liegen $inExchange Einträge; sie werden mit gelöscht." 'Yellow' }
  if ($inBackup -gt 0) { Say "Im Ordner der Sicherungen liegen $inBackup Dateien; sie werden mit gelöscht." 'Yellow' }
  $a = Read-Host "Wirklich wegwerfen? Zum Bestätigen den Namen des Buchs eingeben ($gone)"
  if ("$a".Trim() -cne $gone) { Say 'Abgebrochen. Das Buch ist unverändert.'; return $false }
  if ($s.Volume) {
    $keepDir = Get-StandardBackupDir
    if (Read-YesNo "Vorher das Home sichern? Die Sicherung kommt nach $keepDir. [J/n]" $true) {
      $null = Export-Home (Join-Path $keepDir (Get-BackupFileName $gone (Get-Date -Format 'yyyy-MM-dd-HHmmss'))) -NoRestart
    }
  }
  Stop-Clawbook
  Remove-ClawbookContainer
  if ($s.Volume) {
    $r = Invoke-Wslc volume rm $Volume
    if ($r.Code -ne 0) {
      Say "Das Home-Volume $Volume ließ sich nicht entfernen; das Buch bleibt deshalb bestehen. Einzelheiten stehen im Protokoll." 'Yellow'
      return $false
    }
  }
  Remove-SshEntry
  Remove-TmuxHelperHost
  $folder = $BookDir
  # The description goes first: what may remain of the folder is no book.
  Remove-Item -Force -LiteralPath (Get-BookFile $gone) -ErrorAction SilentlyContinue
  try {
    # "rd" does not follow links (junctions) in the folder; Remove-Item of
    # Windows PowerShell 5.1 can empty their targets.
    if ($env:ComSpec -and (Test-Path -LiteralPath $env:ComSpec)) {
      $null = & $env:ComSpec /c rd /s /q "`"$folder`"" 2>$null
      if (Test-Path -LiteralPath $folder) { throw 'rd: Ordner noch vorhanden' }
    } else { Remove-Item -Recurse -Force -LiteralPath $folder }
  } catch {
    Log ("Ordner {0} löschen: {1}" -f $folder, $_.Exception.Message)
    Say "Der Ordner $folder ließ sich nicht ganz löschen (ist dort noch eine Datei geöffnet?). Löschen Sie ihn von Hand." 'Yellow'
  }
  Say ('Das Buch „{0}“ ist weggeworfen.' -f $gone) 'Green'
  $std = Read-Book $DefaultBook
  if (-not $std) { $std = Get-BookProfile $DefaultBook }
  Set-ActiveBook $std
  Say "Aktives Buch: $BookName"
  return $true
}

# --- CLI clawbook in the container -------------------------------------------
function ConvertFrom-CliJson([string]$Text) {
  # The JSON object from wslc output (stderr may be mixed in); $null if none.
  if (-not $Text) { return $null }
  $start = $Text.IndexOf('{')
  $end = $Text.LastIndexOf('}')
  if ($start -lt 0 -or $end -le $start) { return $null }
  try { return ($Text.Substring($start, $end - $start + 1) | ConvertFrom-Json) }
  catch { Log ("JSON nicht lesbar: {0}" -f $_.Exception.Message); return $null }
}

# All calls of the CLI that the VSCodePacks depend on are in the functions
# Invoke-ClawbookCli, Get-CliStatus, Get-ContainerCourses,
# Get-CourseJsonFromContainer, Get-RestoreState and Invoke-ContainerMenu,
# so a change of the CLI interface stays local.
function Invoke-ClawbookCli([string[]]$CliArgs) {
  # Runs "clawbook <args>" as root in the container with UTF-8 output
  # (course titles); returns @{ Code; Out }.
  $enc = $null
  try { $enc = [Console]::OutputEncoding; [Console]::OutputEncoding = $Utf8NoBom } catch { $enc = $null }
  try { $r = Invoke-Wslc exec $Container clawbook @CliArgs }
  finally { if ($enc) { try { [Console]::OutputEncoding = $enc } catch { $null = $_ } } }
  return $r
}

function Get-CliStatus {
  # "clawbook status --json" of the running container, or $null for an
  # image without the CLI or with an older interface.
  $r = Invoke-ClawbookCli @('status', '--json')
  if ($r.Code -ne 0) { return $null }
  $s = ConvertFrom-CliJson $r.Out
  if (-not $s -or -not ($s.PSObject.Properties.Name -contains 'schnittstelle')) { return $null }
  if ([int]$s.schnittstelle -lt $MinInterface) { return $null }
  return $s
}

function Show-OldImageHint {
  if ($script:OldImageHinted) { return }
  $script:OldImageHinted = $true
  Say 'Hinweis: Das Image im Container ist älter als dieses Skript. Aktualisieren Sie es mit Menüpunkt [2].' 'Yellow'
}

function Test-WslcAvailable {
  return [bool](Get-Command $WslcPath -ErrorAction SilentlyContinue)
}

function ConvertFrom-CliJsonList([string]$Text, [string]$Property) {
  # A JSON list from wslc output: either a bare array or an object with the
  # list in $Property. Returns the entries, or $null if nothing readable.
  if (-not $Text) { return $null }
  $a = $Text.IndexOf('['); $o = $Text.IndexOf('{')
  if ($a -ge 0 -and ($o -lt 0 -or $a -lt $o)) {
    $end = $Text.LastIndexOf(']')
    if ($end -le $a) { return $null }
    try { $list = $Text.Substring($a, $end - $a + 1) | ConvertFrom-Json }
    catch { Log ("JSON nicht lesbar: {0}" -f $_.Exception.Message); return $null }
    # Windows PowerShell 5.1 returns a JSON array as one object: unroll it.
    # The comma keeps an empty list from turning into $null.
    return , @(foreach ($e in $list) { $e })
  }
  $obj = ConvertFrom-CliJson $Text
  if (-not $obj -or -not ($obj.PSObject.Properties.Name -contains $Property)) { return $null }
  return , @(foreach ($e in $obj.$Property) { $e })
}

function Get-ContainerCourses {
  # Courses installed in the container ("clawbook kurse --json"), without
  # the base pack. Returns @{ Ok; Reason = '', 'stopped' or 'old';
  # Courses = @(@{ Id; Title }) }.
  if (-not (Test-WslcAvailable) -or -not (Get-State).Running) { return @{ Ok = $false; Reason = 'stopped'; Courses = @() } }
  $cli = Get-CliStatus
  if (-not $cli -or [int]$cli.schnittstelle -lt $MinInterfaceCourses) { return @{ Ok = $false; Reason = 'old'; Courses = @() } }
  $r = Invoke-ClawbookCli @('kurse', '--json')
  $list = if ($r.Code -eq 0) { ConvertFrom-CliJsonList $r.Out 'kurse' } else { $null }
  if ($null -eq $list) { return @{ Ok = $false; Reason = 'old'; Courses = @() } }
  $courses = @(foreach ($e in $list) {
      $id = "$($e.kennung)"
      if ($id -cnotmatch $PackIdPattern -or $id -eq $DefaultCourse) { continue }
      $title = if ($e.titel) { "$($e.titel)" } else { $id }
      @{ Id = $id; Title = $title }
    })
  Log ("Kurse im Container: {0}" -f (($courses | ForEach-Object { $_.Id }) -join ', '))
  return @{ Ok = $true; Reason = ''; Courses = $courses }
}

function Get-CourseJsonFromContainer([string]$Id) {
  # Merged course description ("clawbook kurs vscode <id> --json") as JSON
  # text; $null if the container does not run or cannot provide it.
  if (-not (Test-WslcAvailable) -or -not (Get-State).Running -or -not (Get-CliStatus)) { return $null }
  $r = Invoke-ClawbookCli @('kurs', 'vscode', $Id, '--json')
  if ($r.Code -ne 0) { return $null }
  $start = $r.Out.IndexOf('{'); $end = $r.Out.LastIndexOf('}')
  if ($start -lt 0 -or $end -le $start) { return $null }
  return $r.Out.Substring($start, $end - $start + 1)
}

function Get-RestoreState {
  # Package restore after an update or import: 'running', 'done', 'failed',
  # 'unknown' (status not readable, e.g. a wslc hiccup) or '' (no restore
  # field: older image).
  $s = Get-CliStatus
  if (-not $s) { return 'unknown' }
  if (-not ($s.PSObject.Properties.Name -contains 'wiederherstellung')) { return '' }
  $v = "$($s.wiederherstellung)".Trim()
  # "läuft" may arrive with a broken umlaut, so compare loosely.
  if ($v -like 'l*uft') { return 'running' }
  if ($v -eq 'fertig') { return 'done' }
  if ($v -eq 'fehler') { return 'failed' }
  return ''
}

function Test-KeyPressed {
  # True (and the key consumed) if a key was pressed; never blocks.
  try {
    if ([Console]::IsInputRedirected) { return $false }
    if ([Console]::KeyAvailable) { $null = [Console]::ReadKey($true); return $true }
  } catch { $null = $_ }
  return $false
}

function Clear-KeyBuffer {
  # Drops keys typed before (e.g. Enter from the menu), so they do not end
  # the wait at once.
  try {
    if ([Console]::IsInputRedirected) { return }
    while ([Console]::KeyAvailable) { $null = [Console]::ReadKey($true) }
  } catch { $null = $_ }
}

function Wait-Restore {
  # Waits while the container restores its packages, so VS Code does not
  # start (or a pack is not set up) before they are there. Returns $true
  # if the restore is not running (any more).
  if ($script:RestoreWaited) { return ((Get-RestoreState) -ne 'running') }
  $script:RestoreWaited = $true
  $state = Get-RestoreState
  if ($state -eq 'running') {
    Say ('Im Container werden gerade die Kurse und Technikpakete wiederhergestellt (nach einer Aktualisierung oder einem Import). ' +
      'Ich warte, bis das fertig ist – höchstens {0} Minuten.' -f $RestoreWaitMinutes) 'Cyan'
    Say 'Mit einer beliebigen Taste brechen Sie das Warten ab.' 'Cyan'
    $deadline = (Get-Date).AddMinutes($RestoreWaitMinutes)
    $aborted = $false
    Clear-KeyBuffer
    while ($state -eq 'running' -and (Get-Date) -lt $deadline) {
      for ($i = 0; $i -lt 10 -and -not $aborted; $i++) {
        if (Test-KeyPressed) { $aborted = $true } else { Start-Sleep -Milliseconds 500 }
      }
      if ($aborted) { break }
      Write-Host -NoNewline '.'
      # An unreadable status is no sign of the end: keep waiting.
      $next = Get-RestoreState
      if ($next -ne 'unknown') { $state = $next }
    }
    Write-Host ''
    if ($state -eq 'running') {
      Say ('Die Wiederherstellung läuft im Hintergrund weiter. Es geht trotzdem weiter; bis sie fertig ist, fehlen im Container noch Werkzeuge. ' +
        'Fehlen danach Erweiterungen in VS Code, richten Sie die VSCodePacks mit Menüpunkt [10] erneut ein.') 'Yellow'
      return $false
    }
    if ($state -eq 'done') { Say 'Die Kurse und Technikpakete sind wiederhergestellt.' 'Green' }
  }
  if ($state -eq 'failed') {
    Say 'Hinweis: Die Wiederherstellung der Kurse und Technikpakete im Container ist fehlgeschlagen. Prüfen Sie sie mit Menüpunkt [11].' 'Yellow'
  }
  return $true
}

function Invoke-ContainerMenu {
  # Menu [11] and -Action pakete: the menu for courses and technology
  # packages lives only in the container ("clawbook pakete"); the terminal
  # is passed through. Afterwards the packs are matched to the courses.
  if (-not (Get-State).Running) {
    Say 'Der Container läuft nicht – ich starte ihn zuerst.' 'Yellow'
    Start-Clawbook
  }
  $info = Get-ContainerCourses
  if (-not $info.Ok) {
    Show-OldImageHint
    Say 'Das Menü für Kurse und Technikpakete gibt es erst mit einem neueren Image.' 'Yellow'
    return
  }
  # Start-Process without a new window hands the console (terminal) through.
  $null = Invoke-Visible $WslcPath @('exec', '-it', $Container, 'clawbook', 'pakete')
  Write-Host ''
  $script:PacksSynced = $false
  Sync-Packs
}

function Save-Stand {
  # Writes ~/.clawbook/stand.json in the running container, so a backup or
  # an update carries the state (packages, course). Skipped on older images.
  if (-not (Get-CliStatus)) { Log 'clawbook stand: CLI nicht verfügbar, übersprungen'; return }
  $r = Invoke-Wslc exec $Container clawbook stand --write --json
  if ($r.Code -eq 0) { Say 'Stand gespeichert (~/.clawbook/stand.json im Home).' }
  else { Say 'Hinweis: Der Stand (~/.clawbook/stand.json) ließ sich nicht speichern. Es geht trotzdem weiter.' 'Yellow' }
}

function Get-AccessPrincipals([string]$Sid, [string]$Domain, [string]$User) {
  # Names for "icacls /grant", best first: the SID (unambiguous also for a
  # domain account), then DOMAIN\user, then the bare user name.
  $list = @()
  if ($Sid -match '^S-1-[0-9-]+$') { $list += "*$Sid" }
  if ($Domain -and $User) { $list += "$Domain\$User" }
  if ($User) { $list += $User }
  return $list
}

function Set-KeyFileAccess([string]$Path, [string]$Right, [bool]$Exclusive) {
  # Grants the current user $Right on the file; with $Exclusive nobody
  # else keeps access (inheritance removed). Tries the principals in turn
  # and checks the result of icacls. Returns $true on success.
  $sid = ''
  try { $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value } catch { $sid = '' }
  foreach ($who in @(Get-AccessPrincipals $sid $env:USERDOMAIN $env:USERNAME)) {
    $list = @($Path)
    if ($Exclusive) { $list += '/inheritance:r' }
    $list += @('/grant:r', "${who}:$Right")
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $out = & icacls @list 2>&1 | ForEach-Object { "$_" } | Out-String; $code = $LASTEXITCODE }
    catch { $out = $_.Exception.Message; $code = -1 }
    $ErrorActionPreference = $prev
    Log ("icacls {0} -> {1}`n{2}" -f ($list -join ' '), $code, "$out".Trim())
    if ($code -eq 0) { return $true }
  }
  return $false
}

function Set-Ssh {
  # Private key via the CLI; older images: read the file directly.
  $privateKey = $null
  if (Get-CliStatus) {
    $k = ConvertFrom-CliJson (Invoke-Wslc exec $Container clawbook key show --private --json).Out
    if ($k -and "$($k.privat)" -match 'BEGIN OPENSSH PRIVATE KEY') { $privateKey = "$($k.privat)" }
  } else {
    Show-OldImageHint
  }
  if (-not $privateKey) {
    $r = Invoke-Wslc exec $Container cat /home/student/.ssh/id_ed25519
    if ($r.Out -match 'BEGIN OPENSSH PRIVATE KEY') { $privateKey = $r.Out }
  }
  if (-not $privateKey) {
    Fail "Der SSH-Schlüssel ließ sich nicht aus dem Container lesen. $TimeoutHint"
  }
  # Readable only by the current user (OpenSSH for Windows refuses keys
  # that others can read).
  if (Test-Path -LiteralPath $KeyFile) {
    $null = Set-KeyFileAccess $KeyFile '(F)' $false
    Remove-Item -Force -LiteralPath $KeyFile
  }
  [IO.File]::WriteAllText($KeyFile, (($privateKey -replace "`r`n", "`n").Trim() + "`n"))
  $keyProtected = Set-KeyFileAccess $KeyFile '(R)' $true

  $text = if (Test-Path -LiteralPath $SshConfig) { [IO.File]::ReadAllText($SshConfig) } else { '' }
  $text = Set-ConfigBlock $text $MarkBegin $MarkEnd (Get-SshBlock $SshHost $SshPort)
  [IO.File]::WriteAllText($SshConfig, $text)
  if ($keyProtected) {
    Say "SSH eingerichtet: Schlüssel $KeyFile, Host '$SshHost' in $SshConfig" 'Green'
  } else {
    Say "SSH eingerichtet (Schlüssel $KeyFile, Host '$SshHost' in $SshConfig), aber die Zugriffsrechte der Schlüsseldatei ließen sich nicht setzen." 'Yellow'
    Say 'Lehnt ssh den Schlüssel ab („UNPROTECTED PRIVATE KEY FILE“ oder „bad permissions“), wenden Sie sich mit dem Protokoll an die Kursbetreuung.' 'Yellow'
  }
}

function Show-Connect {
  Write-Host ''
  Say '================================================================' 'Green'
  if (Test-SeveralBooks) { Say (' clawbook läuft (Buch „{0}“). So geht es weiter:' -f $BookName) 'Green' }
  else { Say ' clawbook läuft. So geht es weiter:' 'Green' }
  Say '================================================================' 'Green'
  Say ' Dieses Skript ist jetzt beendet. Wählen Sie, womit Sie arbeiten:'
  Say ''
  Say ' 1. Terminal: neues PowerShell-Fenster öffnen, dann eingeben:'
  Say "       ssh $SshHost"
  Say ' 2. VS Code: Skript noch einmal starten (hier Pfeiltaste nach oben,'
  Say '    dann Enter) und Menüpunkt [9] wählen. Beim ersten Mal richtet das'
  # A test version leaves the start menu alone, so it does not name it.
  if ($script:TestMode) {
    Say '    ein eigenes VS Code ein.'
  } else {
    Say '    ein eigenes VS Code ein. Später geht es auch über das Startmenü:'
    Say '    „clawbook VS Code“.'
  }
  Say "    Mit eigenem VS Code: Remote-SSH → $SshHost → /home/student/source"
  Say " 3. Remotedesktop: mstsc /v:localhost:$RdpPort"
  Say '    Ohne Passwort. Fragt Windows nach dem Zertifikat: „Ja“ wählen.'
  Say ''
  Say " Austauschordner: $ExchangeDir  (im Container: ~/austausch)"
  Say " Sicherungen:     $BackupDir"
  Say '================================================================' 'Green'
  Write-Host ''
}

function Get-UsedImage($InspectText) {
  # Prefers a readable image name over a sha256 id from wslc inspect.
  $names = @([regex]::Matches("$InspectText", '"Image"\s*:\s*"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
  $readable = @($names | Where-Object { $_ -notmatch '^sha256:' })
  if ($readable.Count -gt 0) { return $readable[0] }
  if ($names.Count -gt 0) { return $names[0] }
  return 'unbekannt'
}

function ConvertTo-ImageKey([string]$Name) {
  # Comparable form of an image name: lower case, without a docker.io/ or
  # library/ prefix; '' for a sha256 id or an unknown name.
  $n = "$Name".Trim().ToLowerInvariant()
  if ($n -eq '' -or $n -eq 'unbekannt' -or $n -match '^sha256:') { return '' }
  return (($n -replace '^docker\.io/', '') -replace '^library/', '')
}

function Test-ImageSwitch([string]$Wanted, $State) {
  # Test mode (an image other than :latest) and the existing container has
  # a readable image name that differs: Enter should switch (menu [2]).
  if ($Wanted -like '*:latest' -or -not $State.Exists) { return $false }
  $used = ConvertTo-ImageKey (Get-UsedImage $State.Inspect)
  return [bool]($used -and $used -ne (ConvertTo-ImageKey $Wanted))
}

function Show-Status {
  $s = Get-State
  if (Test-SeveralBooks) { Say ("Buch:               {0} (Container {1}, SSH-Host {2}, Ordner {3})" -f $BookName, $Container, $SshHost, $BookDir) }
  Say ("Home-Volume:        {0}" -f $(if ($s.Volume) { 'vorhanden' } else { 'noch nicht angelegt' }))
  Say ("Container:          {0}" -f $(if ($s.Running) { 'läuft' } elseif ($s.Exists) { 'angehalten' } else { 'noch nicht angelegt' }))
  Say ("SSH-Port:           {0}" -f $(if (Test-Port $SshPort) { "offen ($SshPort)" } else { "zu ($SshPort)" }))
  Say ("Gewünschtes Image:  {0}" -f $Image)
  Say ("Benutztes Image:    {0}" -f $(if ($s.Exists) { Get-UsedImage $s.Inspect } else { 'noch nicht angelegt' }))
  if ($s.Running) {
    $cli = Get-CliStatus
    if ($cli) {
      $commit = if ($cli.build -and $cli.build.commit) { "$($cli.build.commit)" } else { 'unbekannt' }
      $built = if ($cli.build -and $cli.build.erstellt) { " (erstellt $($cli.build.erstellt))" } else { '' }
      Say ("Schnittstelle:      {0}" -f $cli.schnittstelle)
      Say ("Build:              {0}{1}" -f $commit, $built)
    } else {
      Say 'Schnittstelle:      keine (älteres Image – aktualisieren mit Menüpunkt [2])'
      $b = Invoke-Wslc exec $Container cat /etc/clawbook-build
      Say ("Build:              {0}" -f (($b.Out -split "`n") -join ', '))
    }
  }
  if ($s.Running) {
    $df = ConvertFrom-DfOutput (Invoke-Wslc exec $Container df -B1 --output=used,size /home/student).Out
    if ($df) { Say ("Home belegt:        {0:N1} von {1:N1} GB" -f ($df.Used / 1GB), ($df.Size / 1GB)) }
  }
  $files = @(Get-ChildItem -Path $BackupDir -Filter 'home-*.tar' -ErrorAction SilentlyContinue)
  if ($files.Count -eq 0) { Say ("Sicherungen:        keine (Ordner {0})" -f $BackupDir) }
  else {
    $sum = ($files | Measure-Object -Property Length -Sum).Sum
    Say ("Sicherungen:        {0} Datei(en), zusammen {1:N1} GB (Ordner {2})" -f $files.Count, ($sum / 1GB), $BackupDir)
  }
  Show-PackStatus
}

function ConvertFrom-DfOutput([string]$Text) {
  # "df -B1 --output=used,size": @{ Used; Size } in bytes, $null if unreadable.
  if ("$Text" -match '(?m)^\s*(\d+)\s+(\d+)\s*$') { return @{ Used = [int64]$Matches[1]; Size = [int64]$Matches[2] } }
  return $null
}

function Get-FreeBytes($Path) {
  # -1 if unknown (e.g. network path without drive letter).
  try {
    $drive = (Get-Item -LiteralPath $Path).PSDrive
    if ($drive) { return [int64]$drive.Free }
  } catch { $null = $_ }
  return [int64]-1
}

function Restart-AfterFailure([bool]$WasRunning) {
  # A failed backup must not leave a previously running container stopped.
  if (-not $WasRunning) { return }
  Say 'Starte den Container wieder ...'
  $r = Invoke-Wslc start $Container
  if ($r.Code -eq 0) { Say 'Der Container läuft wieder.' 'Green' }
  else { Say "Der Container ließ sich nicht wieder starten. Wählen Sie im Menü [1] ‚starten und verbinden‘." 'Yellow' }
}

function Resolve-BackupTarget([string]$Target, [bool]$IsFolder, [string]$DefaultDir, [string]$FileName) {
  # Full path of the backup file. No target: the default folder. A folder
  # (existing, or written with a trailing slash): a new file in it.
  # (Join-Path would fail on a drive that does not exist.)
  if (-not $Target) { return [IO.Path]::Combine($DefaultDir, $FileName) }
  if ($IsFolder -or $Target -match '[\\/]$') { return [IO.Path]::Combine($Target, $FileName) }
  return $Target
}

function Test-PathInside([string]$Path, [string]$Root) {
  # True if $Path is $Root or lies below it (compared as text, any case).
  $r = "$Root".TrimEnd('\', '/')
  if (-not $r -or -not $Path) { return $false }
  $p = "$Path".TrimEnd('\', '/')
  return ($p.Equals($r, [StringComparison]::OrdinalIgnoreCase) -or
    $p.StartsWith($r + '\', [StringComparison]::OrdinalIgnoreCase) -or
    $p.StartsWith($r + '/', [StringComparison]::OrdinalIgnoreCase))
}

function Get-DriveFormat([string]$Path) {
  # File system of the drive ('NTFS', 'exFAT', 'FAT32' ...); '' if unknown.
  try {
    $root = [IO.Path]::GetPathRoot($Path)
    if ($root -match '^[A-Za-z]:') { return "$((New-Object IO.DriveInfo $root).DriveFormat)" }
  } catch { $null = $_ }
  return ''
}

function Get-RemovableDrives {
  # Removable drives that are ready (USB sticks): @{ Root; Label; Free }.
  $list = @()
  try {
    foreach ($d in [IO.DriveInfo]::GetDrives()) {
      if ("$($d.DriveType)" -ne 'Removable' -or -not $d.IsReady) { continue }
      $list += @{ Root = $d.RootDirectory.FullName; Label = "$($d.VolumeLabel)"; Free = [int64]$d.AvailableFreeSpace }
    }
  } catch { Log ("Laufwerke: {0}" -f $_.Exception.Message) }
  return $list
}

function Read-BackupTarget {
  # Menu [3]: asks where the backup goes. Enter keeps the backup folder; a
  # number picks a removable drive; anything else is a folder or file path.
  # Returns '' for the default and $null if the user cancels.
  $drives = @()
  $show = $true
  while ($true) {
    if ($show) {
      $drives = @(Get-RemovableDrives)
      Say 'Wohin soll die Sicherung?' 'Cyan'
      Say "  [Enter] $BackupDir"
      for ($i = 0; $i -lt $drives.Count; $i++) {
        $label = if ($drives[$i].Label) { " $($drives[$i].Label)" } else { '' }
        Say ("  [{0}] {1}{2} (Wechsellaufwerk, {3:N1} GB frei)" -f ($i + 1), $drives[$i].Root, $label, ($drives[$i].Free / 1GB))
      }
      Say '  [r] Liste neu laden (Stick gerade eingesteckt)'
      Say '  [0] abbrechen'
      $show = $false
    }
    $a = Read-Host 'Enter, Nummer oder Ordner (z. B. E:\clawbook)'
    $a = "$a".Trim().Trim('"')
    if ($a -eq '') { return '' }
    if ($a -eq '0') { return $null }
    if ($a -eq 'r' -or $a -eq 'R') { $show = $true; continue }
    if ($a -match '^\d{1,3}\z' -and [int]$a -ge 1 -and [int]$a -le $drives.Count) { $a = $drives[[int]$a - 1].Root }
    elseif ($a -notmatch '^([A-Za-z]:([\\/]|\z)|\\\\)') { Say 'Bitte Enter, eine Nummer aus der Liste oder einen vollständigen Pfad eingeben (z. B. E:\clawbook).' 'Yellow'; continue }
    # On a bare drive the backup goes into a folder "clawbook".
    if ($a -match '^[A-Za-z]:[\\/]?\z') { return ($a.Substring(0, 2) + '\clawbook\') }
    # Asked for a folder: everything but a file name ending in .tar is one.
    if ($a -notmatch '(?i)\.tar\z' -and $a -notmatch '[\\/]\z') { $a += '\' }
    return $a
  }
}

function Get-OwnBackupPattern([string]$Book) {
  # File names that Get-BackupFileName gives the backups of this book.
  $stamp = '\d{4}-\d{2}-\d{2}-\d{6}\.tar\z'
  if ($Book -eq $DefaultBook -or -not $Book) { return "^home-$stamp" }
  return ('^home-{0}-{1}' -f [regex]::Escape($Book), $stamp)
}

function Select-OldBackups($Files, [int]$Keep) {
  # The backups beyond the newest $Keep (by time of the last change).
  return @($Files | Sort-Object LastWriteTime -Descending | Select-Object -Skip $Keep)
}

function Remove-OldBackups([int]$Keep = 3) {
  # Menu [3]: offers to delete older backups in the backup folder.
  # Only the regular backups of the active book count: a backup of a
  # discarded book or a file renamed by hand is never cleaned up here.
  $pattern = Get-OwnBackupPattern $BookName
  $all = @(Get-ChildItem -LiteralPath $BackupDir -Filter 'home-*.tar' -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $pattern })
  $old = @(Select-OldBackups $all $Keep)
  if ($old.Count -eq 0) { return }
  $sum = ($old | Measure-Object -Property Length -Sum).Sum
  Say ("In {0} liegen {1} Sicherungen dieses Buchs. Die {2} ältesten belegen {3:N1} GB:" -f $BackupDir, $all.Count, $old.Count, ($sum / 1GB)) 'Yellow'
  foreach ($f in $old) { Say ("  {0}  ({1:yyyy-MM-dd HH:mm}, {2:N1} GB)" -f $f.Name, $f.LastWriteTime, ($f.Length / 1GB)) 'Yellow' }
  if (-not (Read-YesNo ("Die {0} ältesten löschen (die neuesten {1} bleiben)? [j/N]" -f $old.Count, $Keep) $false)) { return }
  foreach ($f in $old) {
    try { Remove-Item -Force -LiteralPath $f.FullName; Say "Gelöscht: $($f.Name)" }
    catch { Log ("Sicherung löschen {0}: {1}" -f $f.FullName, $_.Exception.Message); Say "Nicht gelöscht: $($f.Name)" 'Yellow' }
  }
}

function Export-Home($Target, [switch]$NoRestart) {
  $s = Get-State
  if (-not $s.Volume) { Fail 'Es gibt noch kein Home-Volume, das sich sichern ließe.' }
  Ensure-HelperImage
  $fileName = Get-BackupFileName $BookName (Get-Date -Format 'yyyy-MM-dd-HHmmss')
  $Target = "$Target".Trim().Trim('"')
  if ($Target) {
    $asFolder = $Target -match '[\\/]$'
    try { $Target = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Target) }
    catch { Fail "Das Ziel $Target ist nicht erreichbar (gibt es das Laufwerk?). Ihr Home ist unverändert." }
    $Target = Resolve-BackupTarget $Target ($asFolder -or (Test-Path -LiteralPath $Target -PathType Container)) $BackupDir $fileName
  } else {
    $Target = Resolve-BackupTarget '' $false $BackupDir $fileName
  }
  $dir = Split-Path -Parent $Target
  try { New-Item -ItemType Directory -Force -Path $dir -ErrorAction Stop | Out-Null }
  catch { Fail "Der Zielordner $dir ließ sich nicht anlegen. Ihr Home ist unverändert." }
  # tar writes to "<name>.part" next to the target; an existing backup of
  # that name is only replaced once the new one is complete.
  $name = (Split-Path -Leaf $Target) + '.part'
  $part = Join-Path $dir $name
  $wasRunning = $s.Running
  if ($wasRunning) { Save-Stand }
  Stop-Clawbook
  # Size check: home size (approx.) against free space.
  Say 'Prüfe, wie groß Ihr Home ist und ob genug Platz frei ist ...'
  $du = Invoke-WslcWithDots run --rm -v "${Volume}:/h" $HelperImage du -sb /h
  $need = if ($du.Out -match '^(\d+)') { [int64]$Matches[1] } else { 0 }
  $free = Get-FreeBytes $dir
  if ($need -gt 0 -and $free -ge 0 -and $need * 1.1 -gt $free) {
    Restart-AfterFailure $wasRunning
    Fail ("Zu wenig Platz in {0}: nötig sind etwa {1:N1} GB, frei sind {2:N1} GB. Schaffen Sie Platz und versuchen Sie es dann erneut." -f $dir, ($need * 1.1 / 1GB), ($free / 1GB))
  }
  # Same margin as above: the archive is larger than the files in it.
  if ($need * 1.1 -ge 4GB -and (Get-DriveFormat $dir) -eq 'FAT32') {
    Restart-AfterFailure $wasRunning
    Fail ("Das Laufwerk von {0} ist mit FAT32 formatiert und fasst keine Datei ab 4 GB; die Sicherung kann bis zu {1:N1} GB groß werden. Nehmen Sie ein Laufwerk mit exFAT oder NTFS." -f $dir, ($need * 1.1 / 1GB))
  }
  Say ("Sichere das Home (etwa {0:N1} GB) nach {1}." -f ($need / 1GB), $Target) 'Cyan'
  Say $LongWaitHint 'Cyan'
  # The state file goes in first (and once more at its normal place), so an
  # import finds it at the start of the archive instead of reading through it.
  $sh = 'first=""; [ -f /h/.clawbook/stand.json ] && first=./.clawbook/stand.json; exec tar -C /h -cpf "/out/$1" $first .'
  $r = Invoke-WslcWithDots run --rm -v "${Volume}:/h" -v "${dir}:/out" $HelperImage sh -c $sh sh $name
  $done = ($r.Code -eq 0 -and (Test-Path -LiteralPath $part))
  if ($done) {
    try { Move-Item -Force -LiteralPath $part -Destination $Target }
    catch {
      Log ("Sicherung umbenennen: {0}" -f $_.Exception.Message)
      $done = $false
    }
  }
  if (-not $done) {
    # Never leave a half-written archive; a former backup under the target
    # name stays as it was.
    Remove-Item -Force -LiteralPath $part -ErrorAction SilentlyContinue
    Restart-AfterFailure $wasRunning
    Fail 'Die Sicherung ist fehlgeschlagen. Einzelheiten stehen im Protokoll.'
  }
  Say "Sicherung geschrieben: $Target" 'Green'
  if (Test-PathInside $Target $env:USERPROFILE) {
    Say 'Achtung: Die Sicherung liegt in Ihrem Windows-Profil. Viele Poolrechner löschen das Profil beim Abmelden – kopieren Sie die Datei dort vorher auf einen USB-Stick oder ein anderes Laufwerk.' 'Yellow'
  }
  if ($wasRunning -and -not $NoRestart) { Start-Clawbook }
  return $Target
}

function Select-Backup {
  # Lists the backups of the active book; another book than "standard"
  # also sees those of "standard" (where the backup of a discarded book
  # goes), so a home can move from book to book.
  $dirs = @($BackupDir)
  if ($BookName -ne $DefaultBook) { $dirs += (Get-StandardBackupDir) }
  $files = @(foreach ($d in $dirs) { Get-ChildItem -LiteralPath $d -Filter 'home-*.tar' -ErrorAction SilentlyContinue } ) |
    Sort-Object LastWriteTime -Descending
  $files = @($files)
  if ($files.Count -gt 0) {
    Say 'Vorhandene Sicherungen:'
    for ($i = 0; $i -lt $files.Count; $i++) {
      $where = if (Test-SamePath $files[$i].DirectoryName $BackupDir) { '' } else { ", in $($files[$i].DirectoryName)" }
      Say ("  [{0}] {1}  ({2:N1} GB, {3}{4})" -f ($i + 1), $files[$i].Name, ($files[$i].Length / 1GB), $files[$i].LastWriteTime, $where)
    }
  } else {
    Say "Im Ordner $BackupDir liegt noch keine Sicherung."
  }
  $a = Read-Host 'Nummer wählen oder den vollständigen Pfad zu einer Sicherung eingeben'
  if ($null -eq $a) { $a = '' }
  $a = $a.Trim().Trim('"')
  if ($a -match '^\d+$' -and [int]$a -ge 1 -and [int]$a -le $files.Count) { return $files[[int]$a - 1].FullName }
  if ($a -and (Test-Path -LiteralPath $a -PathType Leaf)) { return (Resolve-Path -LiteralPath $a).Path }
  Fail 'Keine gültige Sicherung gewählt.'
}

function Test-Archive($Dir, $Name) {
  # Readable tar with a clawbook home inside (./.ssh or ./source at top level)?
  # Returns @{ Result = 'ok', 'unreadable' or 'foreign'; Stand = contents of
  # ./.clawbook/stand.json or $null (older backups have none) }. One pass
  # lists the archive (tar skips over the file contents); the state file is
  # then read up to its first occurrence, which backups of this version put
  # at the very start.
  $sh = 'if ! tar -tf "/in/$1" > /tmp/list 2> /tmp/err; then echo CLAWBOOK_UNREADABLE; head -n 5 /tmp/err; ' +
    'elif grep -qE "^(\./)?(\.ssh|source)(/|$)" /tmp/list; then echo CLAWBOOK_OK; ' +
    'm=$(grep -m 1 -E "^(\./)?\.clawbook/stand\.json$" /tmp/list); ' +
    'if [ -n "$m" ]; then echo CLAWBOOK_STAND_BEGIN; tar -xOf "/in/$1" --occurrence=1 "$m"; echo; echo CLAWBOOK_STAND_END; fi; ' +
    'else echo CLAWBOOK_FOREIGN; fi'
  $r = Invoke-WslcWithDots run --rm -v "${Dir}:/in" $HelperImage sh -c $sh sh $Name
  $stand = $null
  if ($r.Out -match '(?s)CLAWBOOK_STAND_BEGIN(.*?)CLAWBOOK_STAND_END') { $stand = ConvertFrom-CliJson $Matches[1] }
  if ($r.Out -match 'CLAWBOOK_OK') { return @{ Result = 'ok'; Stand = $stand } }
  if ($r.Out -match 'CLAWBOOK_FOREIGN') { return @{ Result = 'foreign'; Stand = $null } }
  return @{ Result = 'unreadable'; Stand = $null }
}

function Show-BackupStand($Stand) {
  # Shows what ~/.clawbook/stand.json of a backup says; older backups have none.
  if (-not $Stand) { Log 'Sicherung ohne .clawbook/stand.json (ältere Sicherung)'; return }
  $date = if ($Stand.datum) { "$($Stand.datum)" } else { 'unbekannt' }
  try {
    $date = [datetime]::Parse($date, [Globalization.CultureInfo]::InvariantCulture,
      [Globalization.DateTimeStyles]::RoundtripKind).ToLocalTime().ToString('dd.MM.yyyy HH:mm')
  } catch { $null = $_ }
  $build = if ($Stand.build -and $Stand.build.commit) { "$($Stand.build.commit)" } else { 'unbekannt' }
  # Stand format 2 lists the courses ("kurse"), format 1 one id ("kennung").
  $courses = @($Stand.kurse | Where-Object { $_ } | ForEach-Object { if ($_.kennung) { "$($_.kennung)" } else { "$_" } })
  $id = if ($courses.Count -gt 0) { $courses -join ', ' } elseif ($Stand.kennung) { "$($Stand.kennung)" } else { 'unbekannt' }
  $packages = @($Stand.pakete | Where-Object { $_ } | ForEach-Object { '{0} {1}' -f $_.name, $_.version })
  Say 'Stand der Sicherung:'
  Say ("  Datum:    {0}" -f $date)
  Say ("  Build:    {0}" -f $build)
  if ($courses.Count -gt 0) { Say ("  Kurse:    {0}" -f $id) }
  elseif ($Stand.kennung) { Say ("  Kennung:  {0}" -f $id) }
  else { Say '  Kurse:    keine' }
  Say ("  Pakete:   {0}" -f $(if ($packages.Count -gt 0) { $packages -join ', ' } else { 'keine' }))
}

function Import-Home($Source) {
  if (-not $Source) { $Source = Select-Backup }
  $Source = "$Source".Trim().Trim('"')
  if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) { Fail "Datei nicht gefunden: $Source" }
  $Source = (Resolve-Path -LiteralPath $Source).Path
  $dir = Split-Path -Parent $Source
  $name = Split-Path -Leaf $Source
  Ensure-HelperImage

  Say '[1/5] Prüfe die Sicherung ...' 'Cyan'
  Say $LongWaitHint 'Cyan'
  $check = Test-Archive $dir $name
  if ($check.Result -eq 'unreadable') { Fail "Die Datei ist keine lesbare Sicherung: $Source`nIhr Home ist unverändert." }
  if ($check.Result -eq 'foreign') { Fail "Die Datei sieht nicht wie eine clawbook-Sicherung aus (kein .ssh oder source darin): $Source`nIhr Home ist unverändert." }
  Show-BackupStand $check.Stand

  $s = Get-State
  if ($s.Volume) {
    if (-not (Read-YesNo 'Ihr jetziges Home wird durch die Sicherung ersetzt. Es wird vorher automatisch gesichert. Weiter? [j/N]' $false)) {
      Say 'Abgebrochen. Ihr Home ist unverändert.'
      return
    }
  }
  # Load the main image before anything is removed: no half state without internet.
  Ensure-Image

  $backup = $null
  if ($s.Volume) {
    Say '[2/5] Sichere zuerst Ihr jetziges Home, damit nichts verloren geht ...' 'Cyan'
    $backup = Export-Home '' -NoRestart
  } else {
    Say '[2/5] Kein Home vorhanden, es gibt nichts zu sichern.' 'Cyan'
  }
  $hint = ''
  if ($backup) {
    $hint = "`nIhr vorheriges Home wurde vorher automatisch gesichert: $backup`nMit Menüpunkt [4] und dieser Datei holen Sie den alten Stand zurück."
  }

  Say '[3/5] Entferne den Container und das alte Home ...' 'Cyan'
  Stop-Clawbook
  Remove-ClawbookContainer
  if ($s.Volume) {
    $r = Invoke-Wslc volume rm $Volume
    if ($r.Code -ne 0) { Fail "Das alte Home-Volume ließ sich nicht entfernen.$hint" }
  }
  Ensure-Volume $hint

  Say "[4/5] Spiele $Source ein." 'Cyan'
  Say $LongWaitHint 'Cyan'
  $r = Invoke-WslcWithDots run --rm -v "${Volume}:/h" -v "${dir}:/in" $HelperImage tar -C /h -xpf "/in/$name"
  if ($r.Code -ne 0) { Fail "Das Entpacken der Sicherung ist fehlgeschlagen.$hint" }
  if (Test-Path $KnownHosts) { Remove-Item -Force $KnownHosts }

  Say '[5/5] Starte den Container und richte SSH ein ...' 'Cyan'
  Start-Clawbook
  $check = Invoke-Wslc exec $Container bash -c 'test -s /home/student/.ssh/id_ed25519 && test -d /home/student/source && echo OK'
  if ($check.Out -match 'OK') { Say 'Import geprüft: Schlüssel und ~/source sind da.' 'Green' }
  else { Say 'Hinweis: Im importierten Home fehlt ~/source oder der Schlüssel.' 'Yellow' }
}

function Update-Clawbook {
  Say 'Laufende Programme im Container werden beendet. Speichern Sie offene Dateien und beenden Sie Agenten.' 'Yellow'
  Say 'Ihr Home bleibt erhalten.' 'Yellow'
  if (-not (Read-YesNo 'Jetzt aktualisieren? [J/n]' $true)) { Say 'Abgebrochen.'; return }
  Say "[1/4] Lade die neueste Fassung von $Image." 'Cyan'
  Say 'Das kann einige Minuten dauern – bitte nicht abbrechen und das Fenster offen lassen.' 'Cyan'
  Invoke-Pull $Image
  Ensure-HelperImage
  Say '[2/4] Halte den Container an und entferne ihn (Ihr Home bleibt erhalten) ...' 'Cyan'
  if ((Get-State).Running) { Save-Stand }
  Stop-Clawbook
  Remove-ClawbookContainer
  Say '[3/4] Lege den Container mit dem neuen Image an ...' 'Cyan'
  Assert-PortsFree
  New-Container
  Say '[4/4] Warte auf den Container und richte SSH ein ...' 'Cyan'
  Wait-Ssh
  Set-Ssh
  Show-Connect
}

function Reset-Clawbook {
  Say 'Zurücksetzen löscht Ihr Home im Container. Vorher wird es automatisch gesichert.' 'Yellow'
  Say 'Laufende Programme im Container werden beendet. Speichern Sie offene Dateien und beenden Sie Agenten.' 'Yellow'
  $a = Read-Host 'Wirklich zurücksetzen? Zum Bestätigen „ja“ eingeben'
  if ("$a".Trim() -ne 'ja') { Say 'Abgebrochen.'; return }
  $s = Get-State
  $hint = ''
  if ($s.Volume) {
    Say '[1/4] Sichere Ihr Home ...' 'Cyan'
    $backup = Export-Home '' -NoRestart
    $hint = "`nIhr Home wurde vorher gesichert: $backup`nMit Menüpunkt [4] und dieser Datei holen Sie den alten Stand zurück."
  } else {
    Say '[1/4] Kein Home vorhanden, es gibt nichts zu sichern.' 'Cyan'
  }
  Say '[2/4] Entferne den Container und das Home ...' 'Cyan'
  Stop-Clawbook
  Remove-ClawbookContainer
  if ($s.Volume) {
    $r = Invoke-Wslc volume rm $Volume
    if ($r.Code -ne 0) { Fail "Das Home-Volume ließ sich nicht entfernen.$hint" }
  }
  if (Test-Path $KnownHosts) { Remove-Item -Force $KnownHosts }
  Say '[3/4] Lege Container und neues Home an ...' 'Cyan'
  Assert-PortsFree
  New-Container
  Say '[4/4] Warte auf den Container und richte SSH ein ...' 'Cyan'
  Wait-Ssh
  Set-Ssh
  Show-Connect
}

# --- VSCodePack ------------------------------------------------------------
function Enable-Tls12 {
  # Windows PowerShell 5.1 may still default to older TLS versions.
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  } catch { $null = $_ }
}

function Get-CourseDir([string]$Id) { return (Join-Path $PackRoot $Id) }

function Get-CourseJsonFromWeb([string]$Id) {
  # Course description from the product repository on GitHub.
  Enable-Tls12
  $uri = "$CourseWebBase/$Id.json"
  Log "Kursbeschreibung laden: $uri"
  $prev = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
  try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 30 -Uri $uri }
  finally { $ProgressPreference = $prev }
  return [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
}

# Sources for the course description, tried in order; each returns the JSON
# text, $null or throws. The container (installed course packages) comes
# first; the product repository only knows the base pack.
$CourseSources = @(
  @{ Name = 'Container'; Get = { param($Id) Get-CourseJsonFromContainer $Id } },
  @{ Name = 'GitHub'; Get = { param($Id) if ($Id -eq $DefaultCourse) { Get-CourseJsonFromWeb $Id } } }
)

function Skip-Course([string]$Id, [string]$Reason) {
  # A faulty description of the base pack ends the script; a faulty course
  # is only skipped, so the other packs still get set up.
  if ($Id -eq $DefaultCourse) { Fail $Reason }
  Say ('{0} Das VSCodePack „{1}“ wird übersprungen.' -f $Reason, $Id) 'Yellow'
}

function ConvertFrom-CourseJson([string]$Text, [string]$Id) {
  # Parses and checks a course description (format 1); returns a
  # hashtable, or $null for a faulty course description (see Skip-Course).
  try { $d = $Text.TrimStart([char]0xFEFF) | ConvertFrom-Json }
  catch { Skip-Course $Id ('Die Kursbeschreibung für „{0}“ ist fehlerhaft (kein gültiges JSON).' -f $Id); return $null }
  if ("$($d.format)" -ne '1') {
    Skip-Course $Id ('Die Kursbeschreibung für „{0}“ hat das Format {1}; dieses Skript kennt nur Format 1. Holen Sie das neueste Skript mit dem Befehl von der Startseite.' -f $Id, $d.format)
    return $null
  }
  if ("$($d.kennung)" -ne $Id) {
    Skip-Course $Id ('Die Kursbeschreibung passt nicht zur Kennung „{0}“ (sie nennt „{1}“).' -f $Id, $d.kennung)
    return $null
  }
  $folder = "$($d.ordner)"
  if ($folder -notmatch '^/[A-Za-z0-9._/-]*$') { $folder = $DefaultFolder }
  $win = @(); $cont = @()
  if ($d.windows) { $win = @($d.windows.erweiterungen | Where-Object { $_ } | ForEach-Object { "$_" }) }
  if ($d.container) { $cont = @($d.container.erweiterungen | Where-Object { $_ } | ForEach-Object { "$_" }) }
  # Extension ids end up on a cmd.exe command line: allow only plain ids.
  foreach ($e in @($win + $cont)) {
    if ($e -notmatch '^[A-Za-z0-9][A-Za-z0-9-]*\.[A-Za-z0-9][A-Za-z0-9.-]*(@[A-Za-z0-9.-]+)?$') {
      Skip-Course $Id ('Die Kursbeschreibung für „{0}“ enthält eine ungültige Erweiterung: {1}' -f $Id, $e)
      return $null
    }
  }
  $settings = [ordered]@{}
  if ($d.einstellungen) { foreach ($p in $d.einstellungen.PSObject.Properties) { $settings[$p.Name] = $p.Value } }
  $title = if ($d.titel) { "$($d.titel)" } else { $Id }
  return @{ Id = $Id; Title = $title; Folder = $folder; Windows = $win; Container = $cont; Settings = $settings }
}

function Read-CourseDescription([string]$Id, [switch]$PreferCache) {
  # Loads the course description from the first source that answers and
  # keeps a copy next to the pack; falls back to that copy when offline.
  # $null if neither works.
  $cache = Join-Path (Get-CourseDir $Id) 'vscode.json'
  $hasCache = Test-Path -LiteralPath $cache
  if ($PreferCache -and $hasCache) { return (ConvertFrom-CourseJson ([IO.File]::ReadAllText($cache)) $Id) }
  $text = $null
  foreach ($src in $CourseSources) {
    try {
      $text = & $src.Get $Id
      if ($text) { Log "Kursbeschreibung aus Quelle $($src.Name)"; break }
    } catch { Log ("Kursbeschreibung aus {0} nicht ladbar: {1}" -f $src.Name, $_.Exception.Message) }
  }
  if ($text) {
    $course = ConvertFrom-CourseJson $text $Id
    # A faulty description is not kept and does not replace a good copy.
    if (-not $course) { return $null }
    New-Item -ItemType Directory -Force -Path (Get-CourseDir $Id) | Out-Null
    [IO.File]::WriteAllText($cache, $text, $Utf8NoBom)
    return $course
  }
  if ($hasCache) {
    Say 'Die Kursbeschreibung ließ sich gerade nicht laden; ich nehme die zuletzt gespeicherte.' 'Yellow'
    return (ConvertFrom-CourseJson ([IO.File]::ReadAllText($cache)) $Id)
  }
  return $null
}

function Get-PackVersions([string]$Id) {
  # Installed packs (folders vscode-<version> with Code.exe), newest first.
  $dir = Get-CourseDir $Id
  if (-not (Test-Path -LiteralPath $dir)) { return @() }
  $list = foreach ($f in @(Get-ChildItem -LiteralPath $dir -Directory)) {
    if ($f.Name -match '^vscode-(\d+\.\d+\.\d+)$' -and (Test-Path -LiteralPath (Join-Path $f.FullName 'Code.exe'))) {
      [pscustomobject]@{ Version = [version]$Matches[1]; Path = $f.FullName }
    }
  }
  return @($list | Sort-Object Version -Descending)
}

function Get-LatestVsCode([int]$TimeoutSec = 30, [switch]$NoFallback) {
  # Newest stable Windows ZIP from Microsoft: @{ Version; Url; Sha256 }
  # (Sha256 empty when only the fallback answered); $null if unreachable.
  Enable-Tls12
  try {
    $j = Invoke-RestMethod -UseBasicParsing -TimeoutSec $TimeoutSec -Uri $VsCodeApi
    if ("$($j.productVersion)" -match '^\d+\.\d+\.\d+$' -and "$($j.url)" -match '^https://') {
      Log ("VS Code neueste Version {0}: {1} sha256 {2}" -f $j.productVersion, $j.url, $j.sha256hash)
      return @{ Version = "$($j.productVersion)"; Url = "$($j.url)"; Sha256 = "$($j.sha256hash)" }
    }
    Log "Update-Schnittstelle: unerwartete Antwort"
  } catch { Log ("Update-Schnittstelle nicht erreichbar: {0}" -f $_.Exception.Message) }
  if ($NoFallback) { return $null }
  # Fallback (documented link): it redirects to the versioned file name.
  $loc = ''
  try {
    $req = [Net.HttpWebRequest]::Create($VsCodeLatest)
    $req.Method = 'HEAD'
    $req.AllowAutoRedirect = $false
    $req.Timeout = $TimeoutSec * 1000
    $resp = $req.GetResponse()
    try { $loc = "$($resp.Headers['Location'])" } finally { $resp.Close() }
  } catch [Net.WebException] {
    if ($_.Exception.Response) { $loc = "$($_.Exception.Response.Headers['Location'])" }
    else { Log ("Download-Link nicht erreichbar: {0}" -f $_.Exception.Message) }
  } catch { Log ("Download-Link nicht erreichbar: {0}" -f $_.Exception.Message) }
  if ($loc -match '^https://' -and $loc -match 'VSCode-win32-x64-(\d+\.\d+\.\d+)\.zip$') {
    Log "VS Code neueste Version $($Matches[1]) (Rückfall über Weiterleitung): $loc"
    return @{ Version = $Matches[1]; Url = $loc; Sha256 = '' }
  }
  return $null
}

function Get-PackProcesses([string]$Id) {
  # Names of the running programs that use this course's pack folder: started
  # from it or naming it on their command line (helpers of VS Code do).
  $dir = (Get-CourseDir $Id).TrimEnd('\') + '\'
  try {
    $all = @(Get-CimInstance -ClassName Win32_Process -Property Name, ExecutablePath, CommandLine -OperationTimeoutSec 15 -ErrorAction Stop)
  } catch {
    Log ("Prozessliste: {0}" -f $_.Exception.Message)
    return @(Get-Process -Name Code -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and $_.Path.StartsWith($dir, [StringComparison]::OrdinalIgnoreCase) } |
        ForEach-Object { "$($_.ProcessName).exe" } | Sort-Object -Unique)
  }
  return @($all | Where-Object {
      ($_.ExecutablePath -and $_.ExecutablePath.StartsWith($dir, [StringComparison]::OrdinalIgnoreCase)) -or
      ($_.CommandLine -and $_.CommandLine.IndexOf($dir, [StringComparison]::OrdinalIgnoreCase) -ge 0)
    } | ForEach-Object { $_.Name } | Sort-Object -Unique)
}

function Test-PackRunning([string]$Id) {
  # True if something from this course's pack folder is running.
  return (@(Get-PackProcesses $Id).Count -gt 0)
}

function Save-Download($Url, $Target) {
  # curl.exe (part of Windows 10/11) shows a progress bar; without it
  # Invoke-WebRequest runs without its bar, which slows 5.1 down a lot.
  $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
  if ($curl) {
    $code = Invoke-Visible $curl.Source @('-L', '--fail', '--retry', '3', '--progress-bar', '-o', $Target, $Url)
    return ($code -eq 0)
  }
  Enable-Tls12
  Say 'Lade ohne Fortschrittsanzeige – bitte warten ...'
  $prev = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
  try { Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Target; return $true }
  catch { Log ("Download fehlgeschlagen: {0}" -f $_.Exception.Message); return $false }
  finally { $ProgressPreference = $prev }
}

function Test-MicrosoftSignature($FilePath) {
  # Valid Authenticode signature issued to Microsoft Corporation?
  if (-not (Get-Command Get-AuthenticodeSignature -ErrorAction SilentlyContinue)) {
    Log 'Get-AuthenticodeSignature fehlt'
    return $false
  }
  $sig = Get-AuthenticodeSignature -LiteralPath $FilePath
  $subject = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { '' }
  Log ("Signatur {0}: {1} / {2}" -f $FilePath, $sig.Status, $subject)
  return ("$($sig.Status)" -eq 'Valid' -and $subject -match '(^|,\s*)O=Microsoft Corporation(,|$)')
}

function Move-PackData([string]$Id, $Target, $Previous) {
  # Portable mode: all settings and extensions live in data\. It moves to
  # the new version; the old version stays as a fallback without it. The move
  # is one rename, so data\ is whole on either side. Offers to retry while
  # something holds it; returns $false if the user gives up.
  $newData = Join-Path $Target 'data'
  $oldData = if ($Previous) { Join-Path $Previous 'data' } else { '' }
  $hasOld = $oldData -and (Test-Path -LiteralPath $oldData)
  if (Test-Path -LiteralPath $newData) {
    # An empty data\ must not hide the real one in the older version.
    if (-not $hasOld -or @(Get-ChildItem -Force -LiteralPath $newData).Count -gt 0) { return $true }
    Remove-Item -Force -LiteralPath $newData
  }
  if (-not $hasOld) {
    New-Item -ItemType Directory -Force -Path $newData | Out-Null
    return $true
  }
  while ($true) {
    try {
      Move-Item -LiteralPath $oldData -Destination $newData
      Say 'Ihre Erweiterungen und Einstellungen sind in die neue Version umgezogen.'
      return $true
    } catch {
      Log ("data verschieben: {0}" -f $_.Exception.Message)
    }
    Say 'Ihre VS-Code-Daten lassen sich gerade nicht verschieben: Ein Programm greift noch darauf zu.' 'Yellow'
    $who = @(Get-PackProcesses $Id)
    if ($who.Count -gt 0) { Say ("Noch aktiv: {0}" -f ($who -join ', ')) 'Yellow' }
    else { Say 'Prüfen Sie, ob noch ein VS-Code-Fenster oder ein Explorer-Fenster in diesem Ordner offen ist.' 'Yellow' }
    if ($env:CLAWBOOK_NOPAUSE -eq '1') { return $false }
    if (-not (Read-YesNo 'Alles geschlossen? Noch einmal versuchen? [J/n]' $true)) { return $false }
  }
}

function Remove-OldPacks([string]$Id) {
  # Keeps the newest version and one older as fallback; removes the rest
  # and leftovers of interrupted runs. A folder with data\ always stays: it
  # may hold the only copy of the settings and extensions.
  $dir = Get-CourseDir $Id
  foreach ($t in @(Get-ChildItem -LiteralPath $dir -Directory | Where-Object { $_.Name -like 'vscode-*.tmp' })) {
    if (Test-Path -LiteralPath (Join-Path $t.FullName 'data')) { continue }
    Remove-Item -Recurse -Force -LiteralPath $t.FullName -ErrorAction SilentlyContinue
  }
  $all = @(Get-ChildItem -LiteralPath $dir -Directory | Where-Object { $_.Name -match '^vscode-\d+\.\d+\.\d+$' } |
      Sort-Object { [version]($_.Name -replace '^vscode-', '') } -Descending)
  $keep = @($all | Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'Code.exe') } |
      Select-Object -First 2 | ForEach-Object { $_.FullName })
  foreach ($old in $all) {
    if ($keep -contains $old.FullName) { continue }
    if (Test-Path -LiteralPath (Join-Path $old.FullName 'data')) { continue }
    Say "Lösche die alte Version $($old.Name) ..."
    try { Remove-Item -Recurse -Force -LiteralPath $old.FullName }
    catch {
      Log ("Löschen {0}: {1}" -f $old.FullName, $_.Exception.Message)
      Say "Die alte Version $($old.Name) ließ sich nicht ganz löschen. Das ist nicht schlimm; beim nächsten Aktualisieren versuche ich es wieder." 'Yellow'
    }
  }
}

function Invoke-PackCli($Cmd, [string[]]$ArgList) {
  # Runs the pack's bin\code.cmd (never "code" from PATH); returns @{ Code; Out }.
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $out = & $Cmd @ArgList 2>&1 | ForEach-Object { "$_" } | Out-String
  $code = $LASTEXITCODE
  $ErrorActionPreference = $prev
  Log ("{0} {1} -> {2}`n{3}" -f $Cmd, ($ArgList -join ' '), $code, $out.Trim())
  return @{ Code = $code; Out = $out.Trim() }
}

function Install-PackExtensions($Pack, [string[]]$Ids) {
  # Installs or updates the Windows-side extensions; returns the number of failures.
  $cmd = Join-Path $Pack 'bin\code.cmd'
  $failed = 0
  foreach ($e in @($Ids)) {
    Say "Installiere oder aktualisiere die Erweiterung $e ..."
    $r = Invoke-PackCli $cmd @('--install-extension', $e, '--force')
    if ($r.Out) { Write-Host $r.Out -ForegroundColor DarkGray }
    if ($r.Code -ne 0) {
      Say "Die Erweiterung $e ließ sich nicht installieren. Einzelheiten stehen im Protokoll." 'Yellow'
      $failed++
    }
  }
  return $failed
}

function Skip-JsoncSpace([string]$T, [int]$i) {
  # Skips whitespace and comments; returns the next index, -1 for an open /* comment.
  while ($i -lt $T.Length) {
    $c = $T[$i]
    if ([char]::IsWhiteSpace($c)) { $i++; continue }
    if ($c -eq '/' -and $i + 1 -lt $T.Length) {
      if ($T[$i + 1] -eq '/') {
        $n = $T.IndexOf("`n", $i)
        if ($n -lt 0) { return $T.Length }
        $i = $n + 1; continue
      }
      if ($T[$i + 1] -eq '*') {
        $n = $T.IndexOf('*/', $i + 2)
        if ($n -lt 0) { return -1 }
        $i = $n + 2; continue
      }
    }
    break
  }
  return $i
}

function Skip-JsoncString([string]$T, [int]$i) {
  # $i points at the opening quote; returns the index after the closing one, -1 if open.
  $i++
  while ($i -lt $T.Length) {
    $c = $T[$i]
    if ($c -eq '\') { $i += 2; continue }
    if ($c -eq '"') { return $i + 1 }
    $i++
  }
  return -1
}

function Skip-JsoncValue([string]$T, [int]$i) {
  # Returns the index after the value starting at $i, -1 on a syntax error.
  if ($i -ge $T.Length) { return -1 }
  $c = $T[$i]
  if ($c -eq '"') { return (Skip-JsoncString $T $i) }
  if ($c -eq '{' -or $c -eq '[') {
    $depth = 0
    while ($i -lt $T.Length) {
      $c = $T[$i]
      if ($c -eq '"') {
        $i = Skip-JsoncString $T $i
        if ($i -lt 0) { return -1 }
        continue
      }
      if ($c -eq '/') {
        $j = Skip-JsoncSpace $T $i
        if ($j -lt 0) { return -1 }
        if ($j -gt $i) { $i = $j; continue }
      }
      if ($c -eq '{' -or $c -eq '[') { $depth++ }
      elseif ($c -eq '}' -or $c -eq ']') {
        $depth--
        if ($depth -eq 0) { return $i + 1 }
      }
      $i++
    }
    return -1
  }
  $start = $i
  while ($i -lt $T.Length -and "$($T[$i])" -match '[A-Za-z0-9.+-]') { $i++ }
  if ($i -eq $start) { return -1 }
  return $i
}

function Get-JsoncMembers([string]$T) {
  # Top-level members of a JSON object that may contain comments and
  # trailing commas (settings.json). Returns @{ Members = @(@{ Key;
  # KeyStart; Start; End }); Close = index of the final brace; NeedComma },
  # or $null if the text is not such an object.
  $i = Skip-JsoncSpace $T 0
  if ($i -lt 0 -or $i -ge $T.Length -or $T[$i] -ne '{') { return $null }
  $i++
  $members = New-Object Collections.ArrayList
  $needComma = $false
  while ($true) {
    $i = Skip-JsoncSpace $T $i
    if ($i -lt 0 -or $i -ge $T.Length) { return $null }
    $c = $T[$i]
    if ($c -eq '}') {
      if ((Skip-JsoncSpace $T ($i + 1)) -ne $T.Length) { return $null }
      return @{ Members = $members.ToArray(); Close = $i; NeedComma = $needComma }
    }
    if ($c -eq ',') { $needComma = $false; $i++; continue }
    if ($c -ne '"') { return $null }
    $keyEnd = Skip-JsoncString $T $i
    if ($keyEnd -lt 0) { return $null }
    $key = $T.Substring($i + 1, $keyEnd - $i - 2)
    $keyStart = $i
    $i = Skip-JsoncSpace $T $keyEnd
    if ($i -lt 0 -or $i -ge $T.Length -or $T[$i] -ne ':') { return $null }
    $vs = Skip-JsoncSpace $T ($i + 1)
    if ($vs -lt 0) { return $null }
    $ve = Skip-JsoncValue $T $vs
    if ($ve -lt 0) { return $null }
    [void]$members.Add(@{ Key = $key; KeyStart = $keyStart; Start = $vs; End = $ve })
    $needComma = $true
    $i = $ve
  }
}

function ConvertTo-JsonValue($Value) {
  if ($null -eq $Value) { return 'null' }
  if ($Value -is [bool]) { if ($Value) { return 'true' } else { return 'false' } }
  return (ConvertTo-Json -InputObject $Value -Depth 10 -Compress)
}

function Set-JsoncValues([string]$Text, $Values) {
  # Sets the given top-level keys in a settings.json text and leaves all
  # other content (other settings, comments, layout) as it is. $null if
  # the text cannot be read as an object.
  if ("$Text".Trim() -eq '') { $Text = '{}' }
  $doc = Get-JsoncMembers $Text
  if ($null -eq $doc) { return $null }
  $nl = if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
  $indent = "`t"
  if ($doc.Members.Count -gt 0) {
    $ks = $doc.Members[0].KeyStart
    $ls = $Text.LastIndexOf("`n", [Math]::Max($ks - 1, 0)) + 1
    $lead = $Text.Substring($ls, $ks - $ls)
    if ($lead -match '^[ \t]+$') { $indent = $lead }
  }
  $edits = New-Object Collections.ArrayList
  $missing = New-Object Collections.ArrayList
  foreach ($k in @($Values.Keys)) {
    $json = ConvertTo-JsonValue $Values[$k]
    $hits = @($doc.Members | Where-Object { $_.Key -ceq $k })
    if ($hits.Count -gt 0) {
      foreach ($h in $hits) { [void]$edits.Add(@{ Pos = $h.Start; Len = $h.End - $h.Start; Text = $json }) }
    } else {
      [void]$missing.Add(('{0}{1}: {2}' -f $indent, (ConvertTo-Json -InputObject ([string]$k) -Compress), $json))
    }
  }
  if ($missing.Count -gt 0) {
    $pos = $doc.Close
    $j = $pos - 1
    while ($j -ge 0 -and ($Text[$j] -eq ' ' -or $Text[$j] -eq "`t")) { $j-- }
    $body = ($missing -join (',' + $nl)) + $nl
    if ($j -ge 0 -and $Text[$j] -eq "`n") { $pos = $j + 1 } else { $body = $nl + $body }
    if ($doc.NeedComma) {
      # In a one-line object both insertions meet at the same place: the
      # comma has to come first, so it goes into the same edit.
      $commaAt = $doc.Members[-1].End
      if ($commaAt -eq $pos) { $body = ',' + $body }
      else { [void]$edits.Add(@{ Pos = $commaAt; Len = 0; Text = ',' }) }
    }
    [void]$edits.Add(@{ Pos = $pos; Len = 0; Text = $body })
  }
  foreach ($e in @($edits | Sort-Object { $_.Pos } -Descending)) {
    $Text = $Text.Remove($e.Pos, $e.Len).Insert($e.Pos, $e.Text)
  }
  return $Text
}

function Add-RemotePlatform([string]$Text, [string[]]$Hosts) {
  # Adds "<host>": "linux" to remote.SSH.remotePlatform in a settings.json
  # text for every host that has no entry there; all other content stays.
  # Returns the new text (the same if nothing is missing), $null if the
  # text cannot be read as an object.
  $key = 'remote.SSH.remotePlatform'
  if ("$Text".Trim() -eq '') { $Text = '{}' }
  $doc = Get-JsoncMembers $Text
  if ($null -eq $doc) { return $null }
  $all = [ordered]@{}
  foreach ($h in @($Hosts)) { if ($h) { $all[$h] = 'linux' } }
  if ($all.Count -eq 0) { return $Text }
  $hit = @($doc.Members | Where-Object { $_.Key -ceq $key }) | Select-Object -Last 1
  $inner = if ($hit) { $Text.Substring($hit.Start, $hit.End - $hit.Start) } else { '' }
  $innerDoc = if ($inner) { Get-JsoncMembers $inner } else { $null }
  if ($null -eq $innerDoc) {
    $whole = [ordered]@{}
    $whole[$key] = $all
    return (Set-JsoncValues $Text $whole)
  }
  $missing = [ordered]@{}
  foreach ($h in @($all.Keys)) {
    if (@($innerDoc.Members | Where-Object { $_.Key -ceq $h }).Count -eq 0) { $missing[$h] = 'linux' }
  }
  if ($missing.Count -eq 0) { return $Text }
  $newInner = Set-JsoncValues $inner $missing
  if ($null -eq $newInner) { return $null }
  return $Text.Remove($hit.Start, $hit.End - $hit.Start).Insert($hit.Start, $newInner)
}

function Set-PackRemoteHost($Pack) {
  # Before VS Code starts: the pack knows the platform of the active
  # book's host (a book created after the pack was set up).
  $settingsFile = Join-Path $Pack 'data\user-data\User\settings.json'
  if (-not (Test-Path -LiteralPath $settingsFile)) { return }
  try {
    $text = [IO.File]::ReadAllText($settingsFile)
    $new = Add-RemotePlatform $text @($SshHost)
    if ($null -ne $new -and $new -ne $text) { [IO.File]::WriteAllText($settingsFile, $new, $Utf8NoBom) }
  } catch { Log ("settings.json (Host {0}): {1}" -f $SshHost, $_.Exception.Message) }
}

function Set-PackSettings($Pack, $Course) {
  # Writes the course settings and remote.SSH.defaultExtensions into the
  # pack's settings.json; the student's own settings stay untouched.
  $settingsDir = Join-Path $Pack 'data\user-data\User'
  New-Item -ItemType Directory -Force -Path $settingsDir | Out-Null
  $settingsFile = Join-Path $settingsDir 'settings.json'
  $values = [ordered]@{}
  foreach ($k in @($Course.Settings.Keys)) { $values[$k] = $Course.Settings[$k] }
  $values['remote.SSH.defaultExtensions'] = [object[]]@($Course.Container)
  $text = if (Test-Path -LiteralPath $settingsFile) { [IO.File]::ReadAllText($settingsFile) } else { '' }
  $new = Set-JsoncValues $text $values
  if ($null -eq $new) {
    $bak = '{0}.{1}.bak' -f $settingsFile, (Get-Date -Format 'yyyyMMdd-HHmmss')
    Copy-Item -LiteralPath $settingsFile -Destination $bak
    Say "Ihre settings.json ließ sich nicht lesen. Sie wurde nach $bak gesichert und neu angelegt." 'Yellow'
    $new = Set-JsoncValues '' $values
  }
  # The course names the platform of the host "clawbook"; the hosts of
  # the other books get theirs here, or VS Code would ask on connecting.
  $withHosts = Add-RemotePlatform $new @(Get-Books | ForEach-Object { $_.SshHost })
  if ($null -ne $withHosts) { $new = $withHosts }
  if ($new -ne $text) { [IO.File]::WriteAllText($settingsFile, $new, $Utf8NoBom) }
  Log "settings.json gesetzt: $(@($values.Keys) -join ', ')"
}

function Get-PackTitle([string]$Id) {
  # Title from the course description kept next to the pack; the id if none.
  $cache = Join-Path (Get-CourseDir $Id) 'vscode.json'
  if (Test-Path -LiteralPath $cache) {
    try {
      $d = ([IO.File]::ReadAllText($cache)).TrimStart([char]0xFEFF) | ConvertFrom-Json
      if ($d.titel) { return "$($d.titel)" }
    } catch { Log ("Titel aus {0}: {1}" -f $cache, $_.Exception.Message) }
  }
  return $Id
}

function Get-InstalledPacks {
  # All packs with a usable VS Code: Id, Title, Version and Path of the
  # newest version; the base pack first.
  if (-not (Test-Path -LiteralPath $PackRoot)) { return @() }
  $list = foreach ($d in @(Get-ChildItem -LiteralPath $PackRoot -Directory)) {
    if ($d.Name -cnotmatch $PackIdPattern) { continue }
    $v = @(Get-PackVersions $d.Name)
    if ($v.Count -eq 0) { continue }
    [pscustomobject]@{ Id = $d.Name; Title = (Get-PackTitle $d.Name); Version = $v[0].Version; Path = $v[0].Path }
  }
  return @($list | Sort-Object @{ Expression = { $_.Id -ne $DefaultCourse } }, Id)
}

function Get-LastPack {
  # Id of the pack started last, '' if unknown.
  try {
    if (Test-Path -LiteralPath $LastPackFile) {
      $id = ([IO.File]::ReadAllText($LastPackFile)).Trim()
      if ($id -cmatch $PackIdPattern) { return $id }
    }
  } catch { $null = $_ }
  return ''
}

function Get-ShortcutOwner([string]$Path) {
  # Pack id a start menu entry of this script starts; entries without -Kurs
  # (from older versions) belong to the base pack. '' for a foreign entry.
  try {
    $a = "$((New-Object -ComObject WScript.Shell).CreateShortcut($Path).Arguments)"
  } catch { return '' }
  if ($a -notmatch '-Action\s+vscode(\s|$)') { return '' }
  if ($a -match '-Kurs\s+"?([a-z0-9][a-z0-9-]*)') { return $Matches[1] }
  return $DefaultCourse
}

function Get-ShortcutName([string]$Id, [string]$Title) {
  # "clawbook VS Code" for the base pack, "clawbook VS Code – <title>"
  # otherwise; the id is added when another pack already uses that name.
  if ($Id -eq $DefaultCourse) { return "$ShortcutBase.lnk" }
  $t = (($Title -replace '[\\/:*?"<>|\x00-\x1f]', ' ') -replace '\s+', ' ').Trim().TrimEnd('.')
  if (-not $t) { $t = $Id }
  $name = '{0} – {1}.lnk' -f $ShortcutBase, $t
  $path = Join-Path $StartMenuDir $name
  if ((Test-Path -LiteralPath $path) -and (Get-ShortcutOwner $path) -ne $Id) {
    $name = '{0} – {1} ({2}).lnk' -f $ShortcutBase, $t, $Id
  }
  return $name
}

function Get-PackShortcuts([string]$Id) {
  # Start menu entries of this script that start the pack $Id.
  $found = @()
  if (-not (Test-Path -LiteralPath $StartMenuDir)) { return $found }
  foreach ($f in @(Get-ChildItem -LiteralPath $StartMenuDir -Filter "$ShortcutBase*.lnk" -ErrorAction SilentlyContinue)) {
    if ((Get-ShortcutOwner $f.FullName) -eq $Id) { $found += $f.FullName }
  }
  return $found
}

function Set-PackShortcut($Pack, $Course) {
  # Start menu entry of the current user; no administrator rights needed.
  # It runs this script with -Action vscode -Kurs <id>, so the container
  # starts first. Normal window: questions and error messages stay visible.
  if ($TestMode) {
    # A test version never creates or changes start menu entries: they
    # belong to the normal installation and keep starting clawbook.ps1.
    if (-not $script:ShortcutHinted) {
      $script:ShortcutHinted = $true
      Say 'Testmodus: Die Einträge im Startmenü bleiben unverändert und starten weiter die normale Fassung. Starten Sie VS Code hier über Menüpunkt [9].' 'Yellow'
    }
    return
  }
  $name = Get-ShortcutName $Course.Id $Course.Title
  try {
    New-Item -ItemType Directory -Force -Path $StartMenuDir | Out-Null
    $path = Join-Path $StartMenuDir $name
    # An entry under a former title of the same pack goes away.
    foreach ($old in @(Get-PackShortcuts $Course.Id)) {
      if ($old -ne $path) { Remove-Item -Force -LiteralPath $old -ErrorAction SilentlyContinue }
    }
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $script = Join-Path $AppDir 'clawbook.ps1'
    $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
    $sc.TargetPath = $ps
    $sc.Arguments = ConvertTo-ArgumentString @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $script, '-Action', 'vscode', '-Kurs', $Course.Id)
    $sc.WorkingDirectory = $AppDir
    $sc.WindowStyle = 1
    $sc.IconLocation = (Join-Path $Pack 'Code.exe') + ',0'
    $sc.Description = ('clawbook starten und VS Code (VSCodePack) verbinden: {0}' -f $Course.Title)
    $sc.Save()
    Say ('Verknüpfung „{0}“ im Startmenü angelegt. Sie startet zuerst den Container und dann VS Code.' -f ($name -replace '\.lnk$', '')) 'Green'
  } catch {
    Log ("Verknüpfung: {0}" -f $_.Exception.Message)
    Say 'Die Verknüpfung im Startmenü ließ sich nicht anlegen. Starten Sie VS Code dann über Menüpunkt [9].' 'Yellow'
  }
}

function Clear-VsCodeDownload {
  if (Test-Path -LiteralPath $DownloadDir) { Remove-Item -Recurse -Force -LiteralPath $DownloadDir -ErrorAction SilentlyContinue }
}

function Get-VsCodeZip($Latest) {
  # Downloads the VS Code ZIP once per version into the shared download
  # folder and checks it; further packs of the same run reuse it. Returns
  # the path of the checked file.
  New-Item -ItemType Directory -Force -Path $DownloadDir | Out-Null
  $zip = Join-Path $DownloadDir ("VSCode-win32-x64-{0}.zip" -f $Latest.Version)
  foreach ($o in @(Get-ChildItem -LiteralPath $DownloadDir -File | Where-Object { $_.FullName -ne $zip })) {
    Remove-Item -Force -LiteralPath $o.FullName -ErrorAction SilentlyContinue
  }
  if (Test-Path -LiteralPath $zip) {
    Say ("[1/4] VS Code {0} ist schon heruntergeladen." -f $Latest.Version) 'Cyan'
  } else {
    Say ("[1/4] Lade VS Code {0} direkt bei Microsoft (etwa 150 MB)." -f $Latest.Version) 'Cyan'
    Say 'Das dauert je nach Verbindung ein bis zehn Minuten – bitte nicht abbrechen und das Fenster offen lassen.' 'Cyan'
    $part = "$zip.part"
    if (-not (Save-Download $Latest.Url $part) -or -not (Test-Path -LiteralPath $part)) {
      Remove-Item -Force -LiteralPath $part -ErrorAction SilentlyContinue
      Fail 'Der Download von VS Code ist fehlgeschlagen. Prüfen Sie die Internetverbindung und versuchen Sie es dann erneut.'
    }
    Move-Item -LiteralPath $part -Destination $zip
  }
  Say '[2/4] Prüfe die heruntergeladene Datei ...' 'Cyan'
  if ($Latest.Sha256) {
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash
    if ($hash -ne $Latest.Sha256) {
      Log "SHA-256 erwartet $($Latest.Sha256), erhalten $hash"
      Remove-Item -Force -LiteralPath $zip -ErrorAction SilentlyContinue
      Fail 'Die heruntergeladene Datei ist beschädigt (die Prüfsumme stimmt nicht). Sie wurde gelöscht. Versuchen Sie es erneut.'
    }
  } else {
    Log 'Keine Prüfsumme verfügbar (Rückfall-Weg); es bleibt die Signaturprüfung.'
  }
  return $zip
}

function Install-VsCodePack([string]$Id, $Latest = $null, [switch]$StartFollows) {
  # Sets up or updates the pack $Id. $Latest: VS Code version the caller
  # looked up (several packs in one run share one download). -StartFollows:
  # VS Code starts (or more packs follow) right afterwards, so the hint on
  # how to start it is left out. Returns $true if the pack is ready.
  $course = Read-CourseDescription $Id
  if (-not $course) {
    if ($Id -eq $DefaultCourse) {
      Fail ('Die Kursbeschreibung für „{0}“ ließ sich nicht laden. Prüfen Sie die Internetverbindung und versuchen Sie es dann erneut.' -f $Id)
    }
    Say ('Für den Kurs „{0}“ gibt es keine brauchbare Beschreibung aus dem Container. Dieses VSCodePack wird übersprungen. Ist der Kurs im Container installiert (Menüpunkt [11])?' -f $Id) 'Yellow'
    return $false
  }
  Say ("VSCodePack für: {0} (Kennung {1})" -f $course.Title, $Id) 'Cyan'
  $dir = Get-CourseDir $Id
  New-Item -ItemType Directory -Force -Path $dir | Out-Null

  $ownLatest = -not $Latest
  if ($ownLatest) {
    Say 'Prüfe bei Microsoft, welche VS-Code-Version die neueste ist ...'
    $Latest = Get-LatestVsCode
    if (-not $Latest) { Fail 'Ich konnte bei Microsoft nicht nachsehen, welche VS-Code-Version die neueste ist. Prüfen Sie die Internetverbindung und versuchen Sie es dann erneut.' }
  }
  $installed = @(Get-PackVersions $Id)
  $target = Join-Path $dir ("vscode-{0}" -f $Latest.Version)
  # The settings come from the newest other version that has them; a run that
  # failed earlier can have left a newer version without data\.
  $previous = @($installed | Where-Object { $_.Path -ne $target -and (Test-Path -LiteralPath (Join-Path $_.Path 'data')) } |
      Select-Object -First 1)
  $prevPath = if ($previous.Count -gt 0) { $previous[0].Path } else { '' }

  if (Test-Path -LiteralPath (Join-Path $target 'Code.exe')) {
    Say ("VS Code {0} ist schon installiert und aktuell. Ich gleiche nur Erweiterungen und Einstellungen ab." -f $Latest.Version) 'Green'
  } else {
    $running = @(Get-PackProcesses $Id)
    if ($running.Count -gt 0) {
      Fail ("VS Code aus dem VSCodePack läuft noch ({0}). Schließen Sie alle VS-Code-Fenster und versuchen Sie es dann erneut." -f ($running -join ', '))
    }
    Remove-OldPacks $Id
    $free = Get-FreeBytes $dir
    if ($free -ge 0 -and $free -lt 1GB) {
      Fail ("Zu wenig Platz in {0}: VS Code braucht etwa 1 GB, frei sind {1:N1} GB. Schaffen Sie Platz und versuchen Sie es dann erneut." -f $dir, ($free / 1GB))
    }
    $tmp = "$target.tmp"
    if ($prevPath) { Say ("Installiert ist VS Code {0}; neu ist {1}." -f $previous[0].Version, $Latest.Version) }
    $zip = Get-VsCodeZip $Latest

    Say '[3/4] Entpacke VS Code. Das dauert ein bis drei Minuten ...' 'Cyan'
    $prev = $ProgressPreference; $ProgressPreference = 'SilentlyContinue'
    try { Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force }
    catch {
      Log ("Entpacken: {0}" -f $_.Exception.Message)
      Remove-Item -Recurse -Force -LiteralPath $tmp -ErrorAction SilentlyContinue
      Remove-Item -Force -LiteralPath $zip -ErrorAction SilentlyContinue
      Fail 'Das Entpacken von VS Code ist fehlgeschlagen. Einzelheiten stehen im Protokoll.'
    } finally {
      $ProgressPreference = $prev
    }
    $exe = Join-Path $tmp 'Code.exe'
    if (-not (Test-Path -LiteralPath $exe) -or -not (Test-MicrosoftSignature $exe)) {
      Remove-Item -Recurse -Force -LiteralPath $tmp -ErrorAction SilentlyContinue
      Remove-Item -Force -LiteralPath $zip -ErrorAction SilentlyContinue
      Fail 'Code.exe trägt keine gültige Signatur von Microsoft. Die entpackten Dateien wurden wieder gelöscht. Versuchen Sie es später erneut.'
    }
    if (Test-Path -LiteralPath $target) {
      # Left over from an interrupted run: a folder of this version without
      # Code.exe. Its data\ (settings, extensions) moves into the fresh copy.
      $leftData = Join-Path $target 'data'
      try {
        if (Test-Path -LiteralPath $leftData) { [IO.Directory]::Move($leftData, (Join-Path $tmp 'data')) }
        Remove-Item -Recurse -Force -LiteralPath $target
      } catch {
        Log ("Rest von {0}: {1}" -f $target, $_.Exception.Message)
        $tmpData = Join-Path $tmp 'data'
        if ((Test-Path -LiteralPath $tmpData) -and -not (Test-Path -LiteralPath $leftData)) {
          try { [IO.Directory]::Move($tmpData, $leftData) } catch { Log ("data zurück: {0}" -f $_.Exception.Message) }
        }
        if (-not (Test-Path -LiteralPath (Join-Path $tmp 'data'))) { Remove-Item -Recurse -Force -LiteralPath $tmp -ErrorAction SilentlyContinue }
        Fail "Der unvollständige Ordner $target aus einem früheren Lauf ließ sich nicht ersetzen. Schließen Sie alle VS-Code- und Explorer-Fenster in diesem Ordner und versuchen Sie es dann erneut."
      }
    }
    Rename-Item -LiteralPath $tmp -NewName (Split-Path -Leaf $target)
    Say '[4/4] Richte VS Code ein ...' 'Cyan'
  }

  if (-not (Move-PackData $Id $target $prevPath)) {
    # Without its data the new version must not stay: [9] would start it empty.
    # A download of this run stays for the next try.
    if (-not (Test-Path -LiteralPath (Join-Path $target 'data'))) {
      Remove-Item -Recurse -Force -LiteralPath $target -ErrorAction SilentlyContinue
    }
    Fail "Ihre VS-Code-Daten liegen unverändert in $prevPath\data, die alte Version bleibt nutzbar. Schließen Sie alle VS-Code-Fenster und wählen Sie dann noch einmal Menüpunkt [10]."
  }
  if (Test-PackRunning $Id) {
    Say 'Hinweis: VS Code aus dem VSCodePack läuft gerade. Neue Einstellungen wirken nach einem Neustart von VS Code.' 'Yellow'
  }
  $failed = Install-PackExtensions $target $course.Windows
  Set-PackSettings $target $course
  Remove-OldPacks $Id
  Set-PackShortcut $target $course
  if ($ownLatest) { Clear-VsCodeDownload }
  if ($failed -gt 0) {
    Say 'Nicht alle Erweiterungen ließen sich installieren. Wählen Sie später noch einmal Menüpunkt [10].' 'Yellow'
  }
  Say ("VSCodePack bereit: VS Code {0} in {1}" -f $Latest.Version, $target) 'Green'
  if (-not $StartFollows) {
    if ($TestMode) { Say 'Starten mit Menüpunkt [9].' 'Green' }
    else { Say ('Starten mit Menüpunkt [9] oder über „{0}“ im Startmenü.' -f ((Get-ShortcutName $Id $course.Title) -replace '\.lnk$', '')) 'Green' }
  }
  return $true
}

function Remove-Pack([string]$Id) {
  # Removes a pack completely: all versions, its data (extensions and
  # settings) and its start menu entry. Returns $true on success.
  if (Test-PackRunning $Id) {
    Say 'VS Code aus diesem VSCodePack läuft noch. Schließen Sie alle Fenster dieses VS Code und versuchen Sie es dann erneut.' 'Yellow'
    return $false
  }
  foreach ($l in @(Get-PackShortcuts $Id)) { Remove-Item -Force -LiteralPath $l -ErrorAction SilentlyContinue }
  try { Remove-Item -Recurse -Force -LiteralPath (Get-CourseDir $Id) }
  catch {
    Log ("Pack entfernen {0}: {1}" -f $Id, $_.Exception.Message)
    Say ('Das VSCodePack „{0}“ ließ sich nicht ganz entfernen. Schließen Sie alle VS-Code-Fenster und versuchen Sie es dann erneut.' -f $Id) 'Yellow'
    return $false
  }
  Say ('Das VSCodePack „{0}“ ist entfernt.' -f $Id) 'Green'
  return $true
}

function Remove-OrphanPacks($Courses) {
  # Offers to remove packs whose course is no longer in the container;
  # the base pack always stays.
  # The packs are shared by all books: with several books a pack without a
  # course here may belong to a course in another book.
  if (Test-SeveralBooks) { return }
  $known = @($Courses | ForEach-Object { $_.Id })
  foreach ($p in @(Get-InstalledPacks)) {
    if ($p.Id -eq $DefaultCourse -or $known -contains $p.Id) { continue }
    if (Read-YesNo ('Der Kurs „{0}“ ist im Container nicht mehr installiert. Das VSCodePack entfernen? [j/N]' -f $p.Title) $false) {
      $null = Remove-Pack $p.Id
    }
  }
}

function Install-MissingPacks([string[]]$Ids, [switch]$StartFollows) {
  # Sets up several packs with one VS Code download; returns the number of
  # packs that are ready.
  if ($Ids.Count -eq 0) { return 0 }
  Say 'Prüfe bei Microsoft, welche VS-Code-Version die neueste ist ...'
  $latest = Get-LatestVsCode
  if (-not $latest) { Fail 'Ich konnte bei Microsoft nicht nachsehen, welche VS-Code-Version die neueste ist. Prüfen Sie die Internetverbindung und versuchen Sie es dann erneut.' }
  $ready = 0
  foreach ($id in $Ids) {
    Write-Host ''
    if (Install-VsCodePack $id $latest -StartFollows:$StartFollows) { $ready++ }
  }
  Clear-VsCodeDownload
  return $ready
}

function Sync-Packs([switch]$StartFollows) {
  # Matches the packs to the courses in the container (menu [1], [9], [11]):
  # offers missing packs and the removal of packs without a course. Runs
  # once per run of the script.
  if ($script:PacksSynced) { return }
  $script:PacksSynced = $true
  if (-not (Test-WslcAvailable) -or -not (Get-State).Running) { return }
  if ((Get-RestoreState) -eq 'running') {
    Say 'Im Container werden gerade die Kurse und Technikpakete wiederhergestellt. Den Abgleich mit den VSCodePacks macht das Skript beim nächsten Start von VS Code (Menüpunkt [9]).' 'Yellow'
    return
  }
  $info = Get-ContainerCourses
  if (-not $info.Ok) {
    if ($info.Reason -eq 'old') { Show-OldImageHint }
    return
  }
  $have = @(Get-InstalledPacks | ForEach-Object { $_.Id })
  $wanted = @(foreach ($c in $info.Courses) {
      if ($have -contains $c.Id) { continue }
      $q = 'Im Container ist der Kurs „{0}“ ({1}) installiert, das passende VSCodePack fehlt. Jetzt einrichten? [J/n]' -f $c.Title, $c.Id
      if (Read-YesNo $q $true) { $c.Id }
    })
  $null = Install-MissingPacks $wanted -StartFollows:$StartFollows
  Sync-PackContents (@($DefaultCourse) + @($info.Courses | ForEach-Object { $_.Id }))
  Remove-OrphanPacks $info.Courses
}

function Test-SameWindowsExtensions([string]$OldText, [string[]]$Windows) {
  # True if the course description kept next to the pack ($OldText, JSON)
  # names the same Windows-side extensions as $Windows (order and case do
  # not matter). False without a readable copy.
  if (-not $OldText) { return $false }
  try { $d = $OldText.TrimStart([char]0xFEFF) | ConvertFrom-Json } catch { return $false }
  if (-not $d) { return $false }
  $old = @()
  if ($d.windows) { $old = @($d.windows.erweiterungen | Where-Object { $_ } | ForEach-Object { "$_".ToLowerInvariant() } | Sort-Object -Unique) }
  $new = @($Windows | Where-Object { $_ } | ForEach-Object { "$_".ToLowerInvariant() } | Sort-Object -Unique)
  return (($old -join '|') -eq ($new -join '|'))
}

function Sync-PackContents([string[]]$Ids) {
  # Existing packs follow a changed course description (new extensions of
  # the base pack or of a technology package, settings) without a full
  # update via menu [10]. Only the container is asked (never the GitHub
  # fallback) and only for packs whose course it knows. The copy next to
  # the pack is replaced after the extensions went in, so a failed install
  # is tried again on the next run.
  foreach ($p in @(Get-InstalledPacks)) {
    if ($Ids -notcontains $p.Id) { continue }
    $cache = Join-Path (Get-CourseDir $p.Id) 'vscode.json'
    $old = if (Test-Path -LiteralPath $cache) { [IO.File]::ReadAllText($cache) } else { '' }
    $text = $null
    try { $text = Get-CourseJsonFromContainer $p.Id }
    catch { Log ("Kursbeschreibung {0} aus dem Container nicht ladbar: {1}" -f $p.Id, $_.Exception.Message) }
    if (-not $text -or $text -eq $old) { continue }
    $course = ConvertFrom-CourseJson $text $p.Id
    if (-not $course) { continue }
    # The base pack serves all books: its description differs from book to
    # book by the extensions for the container (they go into the settings).
    # The Windows-side extensions are installed again only if their list
    # changed, not on every change of the book.
    if (Test-SameWindowsExtensions $old $course.Windows) {
      Set-PackSettings $p.Path $course
      [IO.File]::WriteAllText($cache, $text, $Utf8NoBom)
      Log ("VSCodePack {0}: Beschreibung geändert, Windows-Erweiterungen gleich; nur Einstellungen abgeglichen." -f $p.Id)
      if (Test-PackRunning $p.Id) {
        Say 'Hinweis: VS Code aus dem VSCodePack läuft gerade. Neue Einstellungen wirken nach einem Neustart von VS Code.' 'Yellow'
      }
      continue
    }
    Say ('Die Beschreibung des VSCodePacks „{0}“ hat sich geändert; ich gleiche Erweiterungen und Einstellungen ab.' -f $p.Title) 'Cyan'
    if (Test-PackRunning $p.Id) {
      Say 'Hinweis: VS Code aus dem VSCodePack läuft gerade. Neue Einstellungen wirken nach einem Neustart von VS Code.' 'Yellow'
    }
    $failed = Install-PackExtensions $p.Path $course.Windows
    Set-PackSettings $p.Path $course
    if ($failed -gt 0) {
      Say 'Nicht alle Erweiterungen ließen sich installieren. Ich versuche es beim nächsten Start wieder; sonst hilft Menüpunkt [10].' 'Yellow'
      continue
    }
    [IO.File]::WriteAllText($cache, $text, $Utf8NoBom)
  }
}

function Confirm-ContainerForPacks {
  # Starts an existing, stopped container (the course descriptions come
  # from it) and waits for a running package restore. Returns the result
  # of Get-ContainerCourses plus Restored ($false while the restore runs).
  $info = @{ Ok = $false; Reason = 'stopped'; Courses = @(); Restored = $false }
  if (-not (Test-WslcAvailable)) { return $info }
  $s = Get-State
  if (-not $s.Running) {
    if (-not $s.Volume) { return $info }
    Say 'Der Container läuft nicht – ich starte ihn zuerst.' 'Yellow'
    Start-Clawbook
  }
  $restored = Wait-Restore
  $info = Get-ContainerCourses
  $info.Restored = $restored
  return $info
}

function Install-AllPacks([switch]$StartFollows) {
  # Menu [10] [1] and -Action vscode-install without -Kurs: the base pack
  # and one pack per course installed in the container.
  $info = Confirm-ContainerForPacks
  if (-not $info.Ok) {
    if ($info.Reason -eq 'old') { Show-OldImageHint }
    Say 'Ohne Kursangaben aus dem Container richtet das Skript nur das Grundpack „clawbook“ ein.' 'Yellow'
  }
  $ids = @($DefaultCourse) + @($info.Courses | ForEach-Object { $_.Id })
  $ready = Install-MissingPacks $ids -StartFollows
  if ($info.Ok -and $info.Restored) { Remove-OrphanPacks $info.Courses }
  Write-Host ''
  Say ('{0} von {1} VSCodePacks sind bereit.' -f $ready, $ids.Count) 'Green'
  if (-not $StartFollows) {
    if ($TestMode) { Say 'Starten Sie VS Code mit Menüpunkt [9].' 'Green' }
    else { Say 'Starten Sie VS Code mit Menüpunkt [9] oder über die Einträge „clawbook VS Code …“ im Startmenü.' 'Green' }
  }
}

function Select-Pack($Items, [string]$Prompt, [string]$DefaultId = '', [string]$ZeroLabel = 'zurück') {
  # Numbered choice; items have Id, Title and optionally Note. Returns the
  # chosen id, '' for 0.
  Say $Prompt 'Cyan'
  $def = 0
  for ($i = 0; $i -lt $Items.Count; $i++) {
    $note = if ($Items[$i].Note) { " – $($Items[$i].Note)" } else { '' }
    Say ("  [{0}] {1} ({2}){3}" -f ($i + 1), $Items[$i].Title, $Items[$i].Id, $note)
    if ($Items[$i].Id -eq $DefaultId) { $def = $i + 1 }
  }
  Say "  [0] $ZeroLabel"
  while ($true) {
    $a = if ($def) { Read-Host "Auswahl [$def]" } else { Read-Host 'Auswahl' }
    $a = "$a".Trim()
    if ($a -eq '' -and $def) { return $Items[$def - 1].Id }
    if ($a -eq '0') { return '' }
    if ($a -match '^\d+$' -and [int]$a -ge 1 -and [int]$a -le $Items.Count) { return $Items[[int]$a - 1].Id }
    Say 'Bitte eine Zahl aus der Liste eingeben.' 'Yellow'
  }
}

function Install-OnePack([string]$Id) {
  # Menu [10] [2] and -Action vscode-install -Kurs <id>. Without $Id the
  # user chooses among the base pack, the courses in the container and
  # the packs already there. Returns the id that was set up, '' if none.
  $info = Confirm-ContainerForPacks
  if (-not $info.Ok -and $info.Reason -eq 'old') { Show-OldImageHint }
  if (-not $Id) {
    $items = New-Object Collections.ArrayList
    $packs = @(Get-InstalledPacks)
    $seen = @{}
    $all = @(@{ Id = $DefaultCourse; Title = (Get-PackTitle $DefaultCourse) }) + @($info.Courses) +
      @($packs | ForEach-Object { @{ Id = $_.Id; Title = $_.Title } })
    foreach ($c in $all) {
      if ($seen.ContainsKey($c.Id)) { continue }
      $seen[$c.Id] = $true
      $p = @($packs | Where-Object { $_.Id -eq $c.Id })
      $note = if ($p.Count -gt 0) { "eingerichtet, VS Code $($p[0].Version)" } else { 'noch nicht eingerichtet' }
      $title = if ($p.Count -gt 0 -and $p[0].Title -ne $c.Id) { $p[0].Title } else { $c.Title }
      [void]$items.Add([pscustomobject]@{ Id = $c.Id; Title = $title; Note = $note })
    }
    $Id = Select-Pack $items.ToArray() 'Welches VSCodePack möchten Sie einrichten oder aktualisieren?'
    if (-not $Id) { return '' }
  }
  if (Install-VsCodePack $Id -StartFollows) { return $Id }
  return ''
}

function Show-PackMenu {
  # Menu [10]: set up, update or remove VSCodePacks. Sets
  # $script:LeaveMenu when an action ran; "zurück" returns to the main menu.
  while ($true) {
    Write-Host ''
    Say 'VSCodePacks – was möchten Sie tun?' 'Cyan'
    Say '  [1] alle passend zum Container einrichten oder aktualisieren (Vorgabe)'
    Say '  [2] ein einzelnes VSCodePack einrichten oder aktualisieren'
    Say '  [3] ein VSCodePack entfernen'
    Say '  [0] zurück'
    $a = Read-Host 'Auswahl [1]'
    switch ("$a".Trim()) {
      { $_ -eq '' -or $_ -eq '1' } {
        $script:LeaveMenu = $true
        Install-AllPacks -StartFollows
        if (Read-YesNo 'VS Code jetzt starten und mit clawbook verbinden? [J/n]' $true) { $script:PacksSynced = $true; Start-VsCodePack }
        elseif ($TestMode) { Say 'Starten Sie VS Code später mit Menüpunkt [9].' 'Green' }
        else { Say 'Starten Sie VS Code später mit Menüpunkt [9] oder über die Einträge „clawbook VS Code …“ im Startmenü.' 'Green' }
        return
      }
      '2' {
        $id = Install-OnePack ''
        if (-not $id) { continue }
        $script:LeaveMenu = $true
        if (Read-YesNo 'VS Code jetzt starten und mit clawbook verbinden? [J/n]' $true) { Start-VsCodePack $id }
        elseif ($TestMode) { Say 'Starten Sie VS Code später mit Menüpunkt [9].' 'Green' }
        else { Say ('Starten Sie VS Code später mit Menüpunkt [9] oder über „{0}“ im Startmenü.' -f ((Get-ShortcutName $id (Get-PackTitle $id)) -replace '\.lnk$', '')) 'Green' }
        return
      }
      '3' {
        $packs = @(Get-InstalledPacks)
        if ($packs.Count -eq 0) { Say 'Es ist noch kein VSCodePack eingerichtet.' 'Yellow'; continue }
        $items = @($packs | ForEach-Object { [pscustomobject]@{ Id = $_.Id; Title = $_.Title; Note = "VS Code $($_.Version)" } })
        $id = Select-Pack $items 'Welches VSCodePack möchten Sie entfernen?'
        if (-not $id) { continue }
        $title = Get-PackTitle $id
        if (Read-YesNo ('Das VSCodePack „{0}“ ({1}) mit seinen Erweiterungen und Einstellungen entfernen? [j/N]' -f $title, $id) $false) {
          $null = Remove-Pack $id
        } else { Say 'Abgebrochen.' }
        continue
      }
      '0' { return }
      default { Say 'Bitte 1, 2, 3 oder 0 eingeben.' 'Yellow' }
    }
  }
}

function Start-VsCodePack([string]$Id = '') {
  # Menu [9] and -Action vscode [-Kurs <id>]: container first, then the
  # newest version of the chosen pack. Several packs and no -Kurs: the
  # user chooses (default: the pack started last).
  if (-not (Get-State).Running) {
    Say 'Der Container läuft nicht – ich starte ihn zuerst.' 'Yellow'
    Start-Clawbook
  } elseif (-not (Test-Path -LiteralPath $KeyFile)) {
    Set-Ssh
  }
  $null = Wait-Restore
  Sync-Packs -StartFollows
  $packs = @(Get-InstalledPacks)
  if (-not $Id) {
    if ($packs.Count -eq 1) { $Id = $packs[0].Id }
    elseif ($packs.Count -gt 1) {
      $Id = Select-Pack $packs 'Welches VS Code möchten Sie starten?' (Get-LastPack) 'abbrechen'
      if (-not $Id) { Say 'Abgebrochen.'; return }
    } else { $Id = $DefaultCourse }
  }
  if (-not (@($packs | ForEach-Object { $_.Id }) -contains $Id)) {
    if ($Id -eq $DefaultCourse) {
      Say 'Das VSCodePack (ein eigenes VS Code für clawbook) ist noch nicht installiert.' 'Yellow'
    } else {
      Say ('Das VSCodePack für den Kurs „{0}“ ist noch nicht eingerichtet.' -f $Id) 'Yellow'
    }
    if (-not (Read-YesNo 'Jetzt installieren? Dafür lädt das Skript VS Code (etwa 150 MB) direkt bei Microsoft. [J/n]' $true)) {
      Say 'Abgebrochen.'
      return
    }
    if (-not (Install-VsCodePack $Id -StartFollows)) { return }
  }
  $versions = @(Get-PackVersions $Id)
  if ($versions.Count -eq 0) { Fail 'Das VSCodePack ist nach der Installation nicht zu finden.' }
  $course = Read-CourseDescription $Id -PreferCache
  $folder = if ($course) { $course.Folder } else { $DefaultFolder }
  $title = if ($course) { $course.Title } else { $Id }
  $exe = Join-Path $versions[0].Path 'Code.exe'
  Set-PackRemoteHost $versions[0].Path
  $argLine = ConvertTo-ArgumentString @('--remote', "ssh-remote+$SshHost", $folder)
  Say ("Starte VS Code {0} ({1}) und verbinde es mit {2} (Ordner {3}) ..." -f $versions[0].Version, $title, $SshHost, $folder) 'Cyan'
  Log "$exe $argLine"
  Start-Process -FilePath $exe -ArgumentList $argLine -WorkingDirectory $versions[0].Path | Out-Null
  try { [IO.File]::WriteAllText($LastPackFile, "$Id`r`n", $Utf8NoBom) } catch { Log ("zuletzt.txt: {0}" -f $_.Exception.Message) }
  Say 'VS Code öffnet sich in einem eigenen Fenster. Beim ersten Verbinden richtet es sich im Container ein; das dauert ein bis zwei Minuten.' 'Green'
}

function Show-PackStatus {
  $packs = @(Get-InstalledPacks)
  if ($packs.Count -eq 0) {
    Say 'VSCodePacks:        keine (Menüpunkt [10])'
  } else {
    Say 'VSCodePacks:'
    $w = ($packs | ForEach-Object { $_.Id.Length } | Measure-Object -Maximum).Maximum
    foreach ($p in $packs) { Say ("  {0}  {1} (VS Code {2})" -f $p.Id.PadRight($w), $p.Title, $p.Version) }
  }
  # Only if Microsoft answers quickly; otherwise the line is left out.
  $latest = Get-LatestVsCode -TimeoutSec 3 -NoFallback
  if ($latest) {
    $hint = ''
    $old = @($packs | Where-Object { [version]$latest.Version -gt $_.Version })
    if ($old.Count -gt 0) { $hint = ' – aktualisieren mit Menüpunkt [10]' }
    Say ("Neuestes VS Code:  {0}{1}" -f $latest.Version, $hint)
  }
}

# --- tmux-helper -----------------------------------------------------------
function Test-FileSha256([string]$FilePath, [string]$Expected) {
  # True if the file has the expected SHA-256.
  try { $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $FilePath).Hash }
  catch { Log ("SHA-256 von {0}: {1}" -f $FilePath, $_.Exception.Message); return $false }
  if ($hash -ne $Expected) { Log "SHA-256 von $FilePath erwartet $Expected, erhalten $hash"; return $false }
  return $true
}

function Get-TmuxHelperStep([bool]$Exists, [bool]$Current, [bool]$Running) {
  # What Install-TmuxHelper does: 'ready' (the stored exe is the version
  # this script names), 'keep' (another version is running and cannot be
  # replaced now) or 'download'.
  if ($Exists -and $Current) { return 'ready' }
  if ($Exists -and $Running) { return 'keep' }
  return 'download'
}

function Install-TmuxHelper {
  # Fetches the exe in the version named above, on first use and when the
  # stored copy is another version; checks it against the SHA-256 named
  # above. Offline, a stored copy is used as it is. Returns $true if an
  # exe is ready.
  $exists = Test-Path -LiteralPath $TmuxHelperExe
  $current = $exists -and (Test-FileSha256 $TmuxHelperExe $TmuxHelperSha256)
  $step = Get-TmuxHelperStep $exists $current ($exists -and (Test-TmuxHelperRunning))
  if ($step -eq 'ready') { Log "tmux-helper $TmuxHelperVersion ist vorhanden"; return $true }
  if ($step -eq 'keep') {
    # A running exe cannot be replaced: keep it and update on a later start.
    Say "tmux-helper läuft gerade; es bleibt deshalb bei der vorhandenen Fassung. Die Fassung $TmuxHelperVersion kommt beim nächsten Start über Menüpunkt [12], nachdem Sie tmux-helper geschlossen haben." 'Yellow'
    return $true
  }
  New-Item -ItemType Directory -Force -Path $TmuxHelperDir | Out-Null
  $name = Split-Path -Leaf $TmuxHelperExe
  $part = "$TmuxHelperExe.part"
  if ($exists) { Say "Lade tmux-helper $TmuxHelperVersion von GitHub (ersetzt die vorhandene Fassung, etwa 15 MB) ..." 'Cyan' }
  else { Say "Lade tmux-helper $TmuxHelperVersion von GitHub (etwa 15 MB, nur beim ersten Mal) ..." 'Cyan' }
  $ok = (Save-Download "$TmuxHelperReleases/download/$TmuxHelperVersion/$name" $part) -and (Test-Path -LiteralPath $part)
  if (-not $ok) {
    Remove-Item -Force -LiteralPath $part -ErrorAction SilentlyContinue
    if ($exists) { Say 'Der Download hat nicht geklappt; es startet die vorhandene Fassung von tmux-helper.' 'Yellow'; return $true }
    Say 'Der Download von tmux-helper ist fehlgeschlagen. Prüfen Sie die Internetverbindung und versuchen Sie es dann erneut.' 'Yellow'
    return $false
  }
  Say 'Prüfe die heruntergeladene Datei ...'
  if (-not (Test-FileSha256 $part $TmuxHelperSha256)) {
    # Only the fresh download goes; a copy that worked before stays.
    Remove-Item -Force -LiteralPath $part -ErrorAction SilentlyContinue
    Say 'Die heruntergeladene Datei von tmux-helper ist unvollständig oder verändert (die Prüfsumme stimmt nicht). Sie wurde gelöscht; versuchen Sie es später noch einmal mit Menüpunkt [12].' 'Yellow'
    if ($exists) { Say 'Die gespeicherte Fassung bleibt erhalten.' 'Yellow' }
    return $false
  }
  # Started during the download, or still locked: the stored copy stays.
  $replaced = $false
  if (-not ($exists -and (Test-TmuxHelperRunning))) {
    try { Move-Item -Force -LiteralPath $part -Destination $TmuxHelperExe; $replaced = $true }
    catch { Log ("tmux-helper ersetzen: {0}" -f $_.Exception.Message) }
  }
  if (-not $replaced) {
    Remove-Item -Force -LiteralPath $part -ErrorAction SilentlyContinue
    if ($exists) {
      Say "Die Datei von tmux-helper ließ sich nicht ersetzen (sie ist vermutlich noch in Benutzung); es bleibt bei der vorhandenen Fassung. Die Fassung $TmuxHelperVersion kommt beim nächsten Start über Menüpunkt [12]." 'Yellow'
      return $true
    }
    Say "tmux-helper ließ sich nicht in $TmuxHelperDir ablegen. Einzelheiten stehen im Protokoll." 'Yellow'
    return $false
  }
  # For information only; what counts is the SHA-256 of the exe.
  try { [IO.File]::WriteAllText($TmuxHelperTagFile, "$TmuxHelperVersion`r`n", $Utf8NoBom) } catch { $null = $_ }
  Say "tmux-helper $TmuxHelperVersion liegt in $TmuxHelperDir" 'Green'
  return $true
}

function Test-TmuxHelperRunning {
  return (@(Get-Process -Name 'open-tmux-tabs' -ErrorAction SilentlyContinue).Count -gt 0)
}

function Read-TmuxHelperHosts {
  # tmux-helper's host list: @{ Ok; List; HasFile }. Ok is $false if the
  # file is there but not readable as a list.
  $hasFile = Test-Path -LiteralPath $TmuxHelperHosts
  $list = @()
  if ($hasFile) {
    try {
      $text = ([IO.File]::ReadAllText($TmuxHelperHosts)).TrimStart([char]0xFEFF).Trim()
      if ($text -ne '') {
        if (-not $text.StartsWith('[')) { throw 'keine Liste' }
        $list = @(foreach ($e in (ConvertFrom-Json -InputObject $text)) { $e })
      }
    } catch {
      Log ("tmux-helper hosts.json nicht lesbar: {0}" -f $_.Exception.Message)
      return @{ Ok = $false; List = @(); HasFile = $true }
    }
  }
  return @{ Ok = $true; List = $list; HasFile = $hasFile }
}

function Write-TmuxHelperHosts($List, [bool]$HasFile) {
  # Never a half-written file: the new text lands in a temp file that
  # replaces the old one. The first change keeps a copy hosts.json.bak.
  $dir = Split-Path -Parent $TmuxHelperHosts
  $tmp = Join-Path $dir ('hosts.json.{0}.tmp' -f $PID)
  try {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $bak = "$TmuxHelperHosts.bak"
    if ($HasFile -and -not (Test-Path -LiteralPath $bak)) { Copy-Item -LiteralPath $TmuxHelperHosts -Destination $bak }
    # An empty list must stay a list ("[]"), which ConvertTo-Json does not write.
    $json = if (@($List).Count -eq 0) { '[]' } else { ConvertTo-Json -InputObject @($List) -Depth 5 }
    [IO.File]::WriteAllText($tmp, $json, $Utf8NoBom)
    Move-Item -Force -LiteralPath $tmp -Destination $TmuxHelperHosts
    return $true
  } catch {
    Remove-Item -Force -LiteralPath $tmp -ErrorAction SilentlyContinue
    Log ("tmux-helper hosts.json schreiben: {0}" -f $_.Exception.Message)
    return $false
  }
}

function Test-TmuxHostListed($List, [string]$Target) {
  return (@($List | Where-Object { "$($_.ssh_target)" -eq $Target }).Count -gt 0)
}

function Add-TmuxHelperHost {
  # Enters the SSH host of the active book into tmux-helper's host list
  # the way its own "new host" does (display name user@alias, last_used "",
  # use_count 0); other entries stay as they are. Not while tmux-helper
  # runs (it writes the file itself). If the list is unreadable, the user
  # adds the host in tmux-helper with the key n.
  $hint = "Fügen Sie den Host dann in tmux-helper selbst hinzu: Taste n, Eingabe $SshHost."
  $hosts = Read-TmuxHelperHosts
  if (-not $hosts.Ok) {
    Say "Hinweis: Die Host-Liste von tmux-helper ($TmuxHelperHosts) ist nicht lesbar. $hint" 'Yellow'
    return
  }
  if (Test-TmuxHostListed $hosts.List $SshHost) { return }
  if (Test-TmuxHelperRunning) {
    Say "Hinweis: tmux-helper läuft schon; solange bleibt seine Host-Liste unverändert. Beenden Sie es vorher, oder: $hint" 'Yellow'
    return
  }
  $list = @($hosts.List) + [pscustomobject]@{ ssh_target = $SshHost; display_name = "student@$SshHost"; last_used = ''; use_count = 0 }
  if (Write-TmuxHelperHosts $list $hosts.HasFile) { Say "Host '$SshHost' in die Host-Liste von tmux-helper eingetragen." }
  else { Say "Hinweis: Die Host-Liste von tmux-helper ließ sich nicht schreiben. $hint" 'Yellow' }
}

function Remove-TmuxHelperHost {
  # Takes the SSH host of the active book out of tmux-helper's host list
  # (a book is thrown away). Silent if there is nothing to do.
  $hosts = Read-TmuxHelperHosts
  if (-not $hosts.Ok -or -not (Test-TmuxHostListed $hosts.List $SshHost)) { return }
  if (Test-TmuxHelperRunning) {
    Say "Hinweis: tmux-helper läuft; der Host '$SshHost' bleibt deshalb in seiner Liste. Entfernen Sie ihn dort selbst." 'Yellow'
    return
  }
  $list = @($hosts.List | Where-Object { "$($_.ssh_target)" -ne $SshHost })
  if (-not (Write-TmuxHelperHosts $list $hosts.HasFile)) {
    Say "Hinweis: Der Host '$SshHost' ließ sich nicht aus der Host-Liste von tmux-helper entfernen." 'Yellow'
  }
}

function Test-SshAlias {
  # True if the key and the host entry of the active book are there.
  if (-not (Test-Path -LiteralPath $KeyFile) -or -not (Test-Path -LiteralPath $SshConfig)) { return $false }
  return ([IO.File]::ReadAllText($SshConfig) -match ('(?m)^Host ' + [regex]::Escape($SshHost) + '\s*$'))
}

function Start-TmuxHelper {
  # Menu [12]: container first (the sessions live there), then tmux-helper
  # in its own window; this script does not wait for it. The question
  # about a missing Windows Terminal comes before anything is started or
  # downloaded.
  if (-not (Get-Command wt.exe -ErrorAction SilentlyContinue)) {
    Say 'Windows Terminal (wt.exe) fehlt auf diesem Rechner. tmux-helper braucht es, um die Sitzungen als Tabs zu öffnen; ohne Windows Terminal zeigt es die Sitzungen nur an.' 'Yellow'
    Say 'Installieren Sie es aus dem Microsoft Store (https://aka.ms/terminal) oder mit:  winget install Microsoft.WindowsTerminal' 'Yellow'
    Say 'Je nach Rechner braucht das Administrator-Rechte; auf Poolrechnern fragen Sie die IT Ihrer Hochschule.' 'Yellow'
    if (-not (Read-YesNo 'tmux-helper trotzdem laden und starten? [j/N]' $false)) { Say 'Abgebrochen.'; return }
  }
  if (-not (Get-State).Running) {
    Say 'Der Container läuft nicht – ich starte ihn zuerst.' 'Yellow'
    Start-Clawbook
  } elseif (-not (Test-SshAlias)) {
    Set-Ssh
  }
  if (-not (Install-TmuxHelper)) { return }
  Add-TmuxHelperHost
  Log "Starte $TmuxHelperExe"
  try { Start-Process -FilePath $TmuxHelperExe -WorkingDirectory $TmuxHelperDir | Out-Null }
  catch { Log ("tmux-helper starten: {0}" -f $_.Exception.Message); Fail 'tmux-helper ließ sich nicht starten. Einzelheiten stehen im Protokoll.' }
  Say "tmux-helper öffnet sich in einem eigenen Fenster. Wählen Sie dort den Host '$SshHost'; Enter öffnet seine tmux-Sitzungen als Tabs im Windows Terminal." 'Green'
}

function Show-Menu {
  while ($true) {
    $s = Get-State
    # Who has only the book "standard" sees the menu as it always was,
    # plus [13]; the name of the book shows as soon as there are several.
    $several = Test-SeveralBooks
    $disposable = ($BookName -ne $DefaultBook)
    Write-Host ''
    if ($several) { Say ('clawbook – Buch „{0}“ – was möchten Sie tun?' -f $BookName) 'Cyan' }
    else { Say 'clawbook – was möchten Sie tun?' 'Cyan' }
    if (-not $s.Volume) {
      Say '  [1] neu einrichten (Vorgabe)'
      Say '  [2] aus einer Sicherung importieren'
      if ($several) { Say ' [13] Buch wechseln oder neues Buch anlegen' }
      if ($disposable) { Say ' [14] dieses Buch wegwerfen' }
      Say '  [0] beenden'
      $a = "$(Read-Host 'Auswahl [1]')".Trim()
      switch ($a) {
        '' { Start-Clawbook; return }
        '1' { Start-Clawbook; return }
        '2' { Import-Home ''; return }
        '13' { if ($several) { $null = Switch-Book } else { Say 'Bitte 1, 2 oder 0 eingeben.' 'Yellow' } }
        '14' { if ($disposable) { $null = Remove-ActiveBook } else { Say 'Bitte eine Zahl aus dem Menü eingeben.' 'Yellow' } }
        '0' { return }
        default { Say 'Bitte eine Zahl aus dem Menü eingeben.' 'Yellow' }
      }
    } else {
      $state = if ($s.Running) { 'läuft' } elseif ($s.Exists) { 'angehalten' } else { 'noch nicht angelegt' }
      Say "  (Container: $state)"
      # Test mode (an image other than :latest): while the container still
      # has another image, Enter switches to the requested one.
      $imageTestMode = $Image -notlike '*:latest'
      $switch = Test-ImageSwitch $Image $s
      $newTag = $Image -replace '^.*:', ''
      if ($switch) {
        $verb = if ($s.Running) { 'läuft noch mit' } else { 'ist noch angelegt mit' }
        Say ("  Der Container {0} {1}; mit Enter wechseln Sie auf {2}." -f $verb, ((Get-UsedImage $s.Inspect) -replace '^.*:', ''), $newTag) 'Yellow'
      } elseif ($imageTestMode -and $s.Exists -and -not (ConvertTo-ImageKey (Get-UsedImage $s.Inspect))) {
        Say ("  Welches Image der Container hat, ist nicht lesbar; mit [2] wechseln Sie auf {0}." -f $newTag)
      }
      $default = if ($switch) { '2' } else { '1' }
      Say ("  [1] starten und verbinden{0}" -f $(if ($switch) { '' } else { ' (Vorgabe)' }))
      if (-not $imageTestMode) { Say '  [2] auf das neueste Image aktualisieren' }
      else { Say ("  [2] auf das Image {0} wechseln (Testmodus){1}" -f ($Image -replace '^.*:', ''), $(if ($switch) { ' (Vorgabe)' } else { '' })) }
      Say '  [3] mitnehmen: Home als Sicherung speichern'
      Say '  [4] aus einer Sicherung importieren'
      Say '  [5] SSH für VS Code neu einrichten'
      Say '  [6] Status anzeigen'
      Say '  [7] anhalten'
      Say '  [8] zurücksetzen (Home neu, vorher Sicherung)'
      Say '  [9] VS Code starten'
      Say ' [10] VSCodePacks einrichten'
      Say ' [11] Kurse und Technikpakete'
      Say ' [12] tmux-helper starten (tmux-Sitzungen als Tabs)'
      Say ' [13] Buch wechseln oder neues Buch anlegen'
      if ($disposable) { Say ' [14] dieses Buch wegwerfen' }
      Say '  [0] beenden'
      $a = "$(Read-Host "Auswahl [$default]")".Trim()
      if ($a -eq '') { $a = $default }
      switch ($a) {
        '1' { Start-Clawbook; Sync-Packs; return }
        '2' { Update-Clawbook; return }
        '3' {
          $target = Read-BackupTarget
          if ($null -eq $target) { Say 'Abgebrochen, keine Sicherung geschrieben.'; return }
          $null = Export-Home $target; Remove-OldBackups; return
        }
        '4' { Import-Home ''; return }
        '5' { Update-Ssh; return }
        '6' { Show-Status }
        '7' { Stop-Clawbook; Say 'Angehalten.'; return }
        '8' { Reset-Clawbook; return }
        '9' { Start-VsCodePack; return }
        '10' {
          $script:LeaveMenu = $false
          Show-PackMenu
          if ($script:LeaveMenu) { return }
        }
        '11' { Invoke-ContainerMenu; return }
        '12' { Start-TmuxHelper; return }
        '13' { $null = Switch-Book }
        '14' { if ($disposable) { $null = Remove-ActiveBook } else { Say 'Bitte eine Zahl aus dem Menü eingeben.' 'Yellow' } }
        '0' { return }
        default { Say 'Bitte eine Zahl aus dem Menü eingeben.' 'Yellow' }
      }
    }
  }
}

# --- Main --------------------------------------------------------------
Log "=== clawbook.ps1 Action='$Action' Image='$Image' Ref='$Ref' Buch='$Buch'"
if ($Ref -notmatch '^[A-Za-z0-9._/-]+\z') { Fail "CLAWBOOK_REF enthält unzulässige Zeichen: $Ref" }
if ($Image -notmatch '^[A-Za-z0-9][A-Za-z0-9._/:@-]*\z') { Fail "Der Image-Name enthält unzulässige Zeichen: $Image" }
Say "Protokoll: $LogFile" 'DarkGray'
# The former single course id is replaced by one pack per course.
if (Test-Path -LiteralPath $CourseFile) {
  Log 'kurs.txt wird nicht mehr gebraucht und entfernt'
  Remove-Item -Force -LiteralPath $CourseFile -ErrorAction SilentlyContinue
}
try {
  # The book comes first: everything else works on the active book.
  Initialize-Books
  Set-ActiveBook (Select-StartBook)
  # Installing a VSCodePack works without WSL (then only the base pack).
  if ($Action -ne 'vscode-install') { Test-Wslc; Invoke-BookMigration }
  else { $found = Get-Wslc; if ($found) { $script:WslcPath = $found } }
  switch ($Action) {
    'start' { Start-Clawbook }
    'update' { Update-Clawbook }
    'export' { $null = Export-Home $File }
    'import' { Import-Home $File }
    'ssh' { Update-Ssh }
    'status' { Show-Status }
    'stop' { Stop-Clawbook }
    'reset' { Reset-Clawbook }
    'vscode' { Start-VsCodePack $Kurs }
    'vscode-install' { if ($Kurs) { $null = Install-OnePack $Kurs } else { Install-AllPacks } }
    'pakete' { Invoke-ContainerMenu }
    default { Show-Menu }
  }
} catch {
  Fail ("Unerwarteter Fehler: {0}" -f $_.Exception.Message)
}
