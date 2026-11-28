# Runs the whole script once from top to bottom, against a stand-in for
# wslc that only answers and writes down what it was asked. That covers
# what the other tests leave out: parameters, the start of the script and
# the choice of the book. Only where a shell script can stand in for wslc
# (PowerShell 7 on Linux or macOS).

BeforeDiscovery {
  $script:CanRun = ($PSVersionTable.PSVersion.Major -ge 6) -and -not $IsWindows
}

BeforeAll {
  $script:Script = Join-Path (Split-Path -Parent $PSScriptRoot) 'clawbook.ps1'

  function New-World {
    # A new, empty user profile and a wslc that knows no container yet.
    $root = Join-Path ([IO.Path]::GetTempPath()) ('clawbook-smoke-' + [guid]::NewGuid().ToString('N'))
    foreach ($n in @('profile', 'local', 'roaming', 'bin')) { New-Item -ItemType Directory -Force -Path (Join-Path $root $n) | Out-Null }
    $stub = @(
      '#!/bin/sh',
      "echo `"`$*`" >> '$root/wslc.log'",
      'case "$1" in',
      '  version) echo "wslc 3.0.1"; exit 0 ;;',
      '  inspect|volume|image) exit 1 ;;',
      'esac',
      'exit 0'
    ) -join "`n"
    [IO.File]::WriteAllText((Join-Path $root 'bin/wslc'), $stub + "`n")
    chmod +x (Join-Path $root 'bin/wslc')
    return $root
  }

  function Invoke-Script([string]$Root, [string[]]$ScriptArgs) {
    # Returns @{ Code; Out; Calls } of one run of the script.
    $old = @{}
    $set = @{
      USERPROFILE = (Join-Path $Root 'profile'); LOCALAPPDATA = (Join-Path $Root 'local'); APPDATA = (Join-Path $Root 'roaming')
      CLAWBOOK_NOPAUSE = '1'; CLAWBOOK_REF = ''; PATH = (Join-Path $Root 'bin') + [IO.Path]::PathSeparator + $env:PATH
    }
    foreach ($k in $set.Keys) { $old[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $set[$k]) }
    try {
      $log = Join-Path $Root 'wslc.log'
      if (Test-Path $log) { [IO.File]::Delete($log) }
      $out = & (Get-Process -Id $PID).Path -NoProfile -File $script:Script @ScriptArgs 2>&1 | Out-String
      $calls = if (Test-Path $log) { @(Get-Content $log) } else { @() }
      return @{ Code = $LASTEXITCODE; Out = $out; Calls = $calls }
    } finally {
      foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k, $old[$k]) }
    }
  }
}

Describe 'clawbook.ps1 from start to end' -Skip:(-not $script:CanRun) {
  It 'shows the status on a computer without clawbook and creates the book "standard"' {
    $root = New-World
    $r = Invoke-Script $root @('-Action', 'status')
    $r.Code | Should -Be 0 -Because $r.Out
    $r.Out | Should -Match 'Home-Volume:\s+noch nicht angelegt'
    $r.Out | Should -Not -Match 'Buch:' -Because 'with one book nothing shows of books'
    $book = Join-Path $root 'profile/clawbook/standard'
    Test-Path (Join-Path $book 'buch.json') | Should -BeTrue
    Test-Path (Join-Path $book 'austausch') | Should -BeTrue
    Test-Path (Join-Path $book 'sicherungen') | Should -BeTrue
    $r.Calls | Should -Contain 'volume inspect clawbook-home'
    $r.Calls | Should -Contain 'inspect clawbook'
  }

  It 'leaves an installation from before there were books in place for a single action' {
    $root = New-World
    $old = Join-Path $root 'profile/clawbook'
    New-Item -ItemType Directory -Force -Path (Join-Path $old 'austausch'), (Join-Path $old 'sicherungen') | Out-Null
    [IO.File]::WriteAllText((Join-Path $old 'sicherungen/home-2026-11-01-080000.tar'), 'x')
    $r = Invoke-Script $root @('-Action', 'status')
    $r.Code | Should -Be 0 -Because $r.Out
    $r.Out | Should -Match '1 Datei\(en\)'
    Test-Path (Join-Path $old 'sicherungen/home-2026-11-01-080000.tar') | Should -BeTrue
    Test-Path (Join-Path $old 'standard/austausch') | Should -BeFalse
    Test-Path (Join-Path $old 'standard/sicherungen') | Should -BeFalse
  }

  It 'works on the book named by -Buch' {
    $root = New-World
    $book = Join-Path $root 'profile/clawbook/iot'
    New-Item -ItemType Directory -Force -Path $book | Out-Null
    [IO.File]::WriteAllText((Join-Path $book 'buch.json'),
      '{"format":1,"name":"iot","container":"clawbook-iot","volume":"clawbook-home-iot","sshPort":2223,"rdpPort":3391,"sshHost":"clawbook-iot","austausch":""}')
    $r = Invoke-Script $root @('-Action', 'status', '-Buch', 'iot')
    $r.Code | Should -Be 0 -Because $r.Out
    $r.Out | Should -Match 'Buch:\s+iot \(Container clawbook-iot, SSH-Host clawbook-iot'
    $r.Calls | Should -Contain 'volume inspect clawbook-home-iot'
    $r.Calls | Should -Contain 'inspect clawbook-iot'
    $r.Calls | Should -Not -Contain 'inspect clawbook'
    [IO.File]::ReadAllText((Join-Path $root 'local/clawbook/buch.txt')).Trim() | Should -Be 'iot'
  }

  It 'takes the book used last when it cannot ask' {
    $root = New-World
    $book = Join-Path $root 'profile/clawbook/iot'
    New-Item -ItemType Directory -Force -Path $book | Out-Null
    [IO.File]::WriteAllText((Join-Path $book 'buch.json'),
      '{"format":1,"name":"iot","container":"clawbook-iot","volume":"clawbook-home-iot","sshPort":2223,"rdpPort":3391,"sshHost":"clawbook-iot","austausch":""}')
    (Invoke-Script $root @('-Action', 'status', '-Buch', 'iot')).Code | Should -Be 0
    $r = Invoke-Script $root @('-Action', 'status')
    $r.Code | Should -Be 0 -Because $r.Out
    $r.Calls | Should -Contain 'inspect clawbook-iot'
  }

  It 'ends with an error for a book that does not exist' {
    $root = New-World
    $r = Invoke-Script $root @('-Action', 'status', '-Buch', 'fehlt')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'fehlt'
    $r.Out | Should -Match 'standard'
  }

  It 'refuses a book name that is none' {
    $root = New-World
    $r = Invoke-Script $root @('-Action', 'status', '-Buch', '..\x')
    $r.Code | Should -Not -Be 0
    Test-Path (Join-Path $root 'profile/clawbook/standard') | Should -BeFalse
  }

  It 'refuses an image name with characters that do not belong there' {
    $root = New-World
    $r = Invoke-Script $root @('-Action', 'status', '-Image', 'x;calc')
    $r.Code | Should -Be 1
    $r.Calls.Count | Should -Be 0
  }

  It 'does not back up a home that does not exist' {
    $root = New-World
    $r = Invoke-Script $root @('-Action', 'export')
    $r.Code | Should -Be 1
    $r.Out | Should -Match 'kein Home-Volume'
  }
}
