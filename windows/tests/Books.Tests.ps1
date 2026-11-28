# Tests of the book logic: names, ports, the description buch.json, the SSH
# block per book and the move of an installation from before there were
# books into the book "standard".

BeforeAll {
  . $PSScriptRoot/Import-Clawbook.ps1
  $script:Root = Import-Clawbook
  Mock -ModuleName ClawbookUnderTest Say { }

  function New-TestFolder([string]$Path, [string[]]$Files = @()) {
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
    foreach ($f in $Files) { [IO.File]::WriteAllText((Join-Path $Path $f), $f) }
  }
}

Describe 'Test-BookName' {
  It 'accepts <Name>' -ForEach @(
    @{ Name = 'iot' }, @{ Name = 'kurs-inf-2' }, @{ Name = 'a' }, @{ Name = '7' }, @{ Name = ('a' * 24) }
  ) {
    Test-BookName $Name | Should -Be ''
  }

  It 'refuses <Name>' -ForEach @(
    @{ Name = '' }, @{ Name = 'IoT' }, @{ Name = 'mein buch' }, @{ Name = '-x' }, @{ Name = 'x-' },
    @{ Name = [string][char]0xE4 }, @{ Name = 'a_b' }, @{ Name = 'a.b' }, @{ Name = ('a' * 25) }
  ) {
    Test-BookName $Name | Should -Not -Be ''
  }

  It 'refuses the reserved name <Name>' -ForEach @(
    @{ Name = 'standard' }, @{ Name = 'austausch' }, @{ Name = 'sicherungen' }, @{ Name = 'home' },
    @{ Name = 'con' }, @{ Name = 'nul' }, @{ Name = 'com1' }, @{ Name = 'lpt9' }
  ) {
    Test-BookName $Name | Should -Match 'reserviert'
  }

  It 'refuses a name that a book already has' {
    Test-BookName 'iot' @('standard', 'iot') | Should -Match 'gibt es schon'
    Test-BookName 'iot2' @('standard', 'iot') | Should -Be ''
  }
}

Describe 'Get-BookProfile' {
  It 'gives the book "standard" the names of an installation without books' {
    $b = Get-BookProfile 'standard'
    $b.Container | Should -Be 'clawbook'
    $b.Volume | Should -Be 'clawbook-home'
    $b.SshHost | Should -Be 'clawbook'
    $b.SshPort | Should -Be 2222
    $b.RdpPort | Should -Be 3390
  }

  It 'puts the name of another book into container, volume and SSH host' {
    $b = Get-BookProfile 'iot' 2223 3391
    $b.Container | Should -Be 'clawbook-iot'
    $b.Volume | Should -Be 'clawbook-home-iot'
    $b.SshHost | Should -Be 'clawbook-iot'
    $b.SshPort | Should -Be 2223
    $b.RdpPort | Should -Be 3391
  }
}

Describe 'buch.json' {
  It 'survives writing and reading' {
    $b = Get-BookProfile 'iot' 2223 3391
    $b.Exchange = 'C:\Users\a b\clawbook\iot\austausch'
    $back = ConvertFrom-BookJson (ConvertTo-BookJson $b) 'iot'
    foreach ($k in @('Name', 'Container', 'Volume', 'SshHost', 'SshPort', 'RdpPort', 'Exchange')) { $back[$k] | Should -Be $b[$k] }
  }

  It 'carries the documented keys' {
    $d = ConvertTo-BookJson (Get-BookProfile 'standard') | ConvertFrom-Json
    $d.format | Should -Be 1
    $d.name | Should -Be 'standard'
    $d.container | Should -Be 'clawbook'
    $d.volume | Should -Be 'clawbook-home'
    $d.sshPort | Should -Be 2222
    $d.rdpPort | Should -Be 3390
    $d.sshHost | Should -Be 'clawbook'
  }

  It 'is no book in a folder with a reserved name, whatever it says' {
    $text = '{"format":1,"name":"austausch","container":"clawbook-austausch","volume":"clawbook-home-austausch","sshPort":2223,"rdpPort":3391,"sshHost":"clawbook-austausch"}'
    ConvertFrom-BookJson $text 'austausch' | Should -BeNullOrEmpty
  }

  It 'is read with a byte order mark in front' {
    $text = [char]0xFEFF + (ConvertTo-BookJson (Get-BookProfile 'standard'))
    (ConvertFrom-BookJson $text 'standard').Container | Should -Be 'clawbook'
  }

  It 'is refused: <Why>' -ForEach @(
    @{ Why = 'no JSON'; Text = 'kein json' }
    @{ Why = 'empty'; Text = '' }
    @{ Why = 'unknown format'; Text = '{"format":2,"name":"iot","container":"clawbook-iot","volume":"clawbook-home-iot","sshPort":2223,"rdpPort":3391,"sshHost":"clawbook-iot"}' }
    @{ Why = 'name differs from the folder'; Text = '{"format":1,"name":"abc","container":"clawbook-iot","volume":"clawbook-home-iot","sshPort":2223,"rdpPort":3391,"sshHost":"clawbook-iot"}' }
    @{ Why = 'container name with a blank'; Text = '{"format":1,"name":"iot","container":"clawbook iot","volume":"clawbook-home-iot","sshPort":2223,"rdpPort":3391,"sshHost":"clawbook-iot"}' }
    @{ Why = 'SSH host with an option'; Text = '{"format":1,"name":"iot","container":"clawbook-iot","volume":"clawbook-home-iot","sshPort":2223,"rdpPort":3391,"sshHost":"-oProxyCommand=x"}' }
    @{ Why = 'container of another book'; Text = '{"format":1,"name":"iot","container":"clawbook","volume":"clawbook-home-iot","sshPort":2223,"rdpPort":3391,"sshHost":"clawbook-iot"}' }
    @{ Why = 'volume of another book'; Text = '{"format":1,"name":"iot","container":"clawbook-iot","volume":"clawbook-home","sshPort":2223,"rdpPort":3391,"sshHost":"clawbook-iot"}' }
    @{ Why = 'SSH host that is a key file name'; Text = '{"format":1,"name":"iot","container":"clawbook-iot","volume":"clawbook-home-iot","sshPort":2223,"rdpPort":3391,"sshHost":"id_ed25519"}' }
    @{ Why = 'port below 1024'; Text = '{"format":1,"name":"iot","container":"clawbook-iot","volume":"clawbook-home-iot","sshPort":22,"rdpPort":3391,"sshHost":"clawbook-iot"}' }
    @{ Why = 'port that is no number'; Text = '{"format":1,"name":"iot","container":"clawbook-iot","volume":"clawbook-home-iot","sshPort":"22a","rdpPort":3391,"sshHost":"clawbook-iot"}' }
    @{ Why = 'both ports the same'; Text = '{"format":1,"name":"iot","container":"clawbook-iot","volume":"clawbook-home-iot","sshPort":2223,"rdpPort":2223,"sshHost":"clawbook-iot"}' }
  ) {
    ConvertFrom-BookJson $Text 'iot' | Should -BeNullOrEmpty
  }
}

Describe 'Get-FreePort' {
  It 'takes the first port when nothing is in the way' {
    Get-FreePort 2223 @() { $false } | Should -Be 2223
  }

  It 'skips the ports of other books' {
    Get-FreePort 2223 @(2223, 2224, 3390) { $false } | Should -Be 2225
  }

  It 'skips ports that are in use' {
    Get-FreePort 2223 @() { param($p) $p -lt 2226 } | Should -Be 2226
  }

  It 'returns 0 when no port fits' {
    Get-FreePort 2223 @() { $true } | Should -Be 0
  }

  It 'never passes port 65535' {
    Get-FreePort 65535 @(65535) { $false } | Should -Be 0
  }
}

Describe 'Get-BackupFileName' {
  It 'keeps the former name for the book "standard"' {
    Get-BackupFileName 'standard' '2026-11-30-101500' | Should -Be 'home-2026-11-30-101500.tar'
  }

  It 'names the book otherwise' {
    Get-BackupFileName 'iot' '2026-11-30-101500' | Should -Be 'home-iot-2026-11-30-101500.tar'
    Get-BackupFileName 'iot' '2026-11-30-101500' | Should -BeLike 'home-*.tar'
  }
}

Describe 'Resolve-BookFolder' {
  It 'new=<New> former=<Legacy> -> <Expected>' -ForEach @(
    @{ New = $false; Legacy = $false; Expected = 'new' }
    @{ New = $false; Legacy = $true; Expected = 'legacy' }
    @{ New = $true; Legacy = $false; Expected = 'new' }
    @{ New = $true; Legacy = $true; Expected = 'new' }
  ) {
    Resolve-BookFolder $New $Legacy | Should -Be $Expected
  }
}

Describe 'Get-MigrationPlan' {
  It 'offers the move in the menu while a former folder exists' {
    $p = Get-MigrationPlan 'standard' $true $true '' $true
    $p.Offer | Should -BeTrue
    $p.Exchange | Should -BeTrue
    $p.Backup | Should -BeTrue
  }

  It 'moves only what is there' {
    $p = Get-MigrationPlan 'standard' $false $true '' $true
    $p.Offer | Should -BeTrue
    $p.Exchange | Should -BeFalse
    $p.Backup | Should -BeTrue
  }

  It 'offers it with -Action start' {
    (Get-MigrationPlan 'standard' $true $false 'start' $true).Offer | Should -BeTrue
  }

  It 'does not offer it: <Why>' -ForEach @(
    @{ Why = 'nothing to move'; Book = 'standard'; Ex = $false; Bk = $false; Act = ''; Inter = $true }
    @{ Why = 'another book is active'; Book = 'iot'; Ex = $true; Bk = $true; Act = ''; Inter = $true }
    @{ Why = 'no console to ask on'; Book = 'standard'; Ex = $true; Bk = $true; Act = ''; Inter = $false }
    @{ Why = 'a single action runs (vscode)'; Book = 'standard'; Ex = $true; Bk = $true; Act = 'vscode'; Inter = $true }
    @{ Why = 'a single action runs (export)'; Book = 'standard'; Ex = $true; Bk = $true; Act = 'export'; Inter = $true }
    @{ Why = 'a single action runs (status)'; Book = 'standard'; Ex = $true; Bk = $true; Act = 'status'; Inter = $true }
  ) {
    $p = Get-MigrationPlan $Book $Ex $Bk $Act $Inter
    $p.Offer | Should -BeFalse
    $p.Exchange | Should -BeFalse
    $p.Backup | Should -BeFalse
  }
}

Describe 'Test-InspectHasPath' {
  BeforeAll {
    $script:Old = 'C:\Users\anna\clawbook\austausch'
    $script:New = 'C:\Users\anna\clawbook\standard\austausch'
  }

  It 'finds the folder written with JSON-escaped backslashes' {
    $inspect = '{"Mounts":[{"Source":"C:\\Users\\anna\\clawbook\\austausch","Destination":"/home/student/austausch"}]}'
    Test-InspectHasPath $inspect $script:Old | Should -BeTrue
  }

  It 'finds the folder written plainly and in another case' {
    Test-InspectHasPath 'Binds: c:\users\ANNA\clawbook\austausch:/home/student/austausch' $script:Old | Should -BeTrue
  }

  It 'does not take the folder of the book for the former folder' {
    $inspect = '{"Source":"C:\\Users\\anna\\clawbook\\standard\\austausch"}'
    Test-InspectHasPath $inspect $script:Old | Should -BeFalse
    Test-InspectHasPath $inspect $script:New | Should -BeTrue
  }

  It 'does not take a longer name for the folder' {
    Test-InspectHasPath '{"Source":"C:\\Users\\anna\\clawbook\\austausch2"}' $script:Old | Should -BeFalse
    Test-InspectHasPath '{"Source":"C:\\Users\\anna\\clawbook\\austausch\\unter"}' $script:Old | Should -BeFalse
  }

  It 'is false without text or path' {
    Test-InspectHasPath '' $script:Old | Should -BeFalse
    Test-InspectHasPath 'x' '' | Should -BeFalse
  }
}

Describe 'Test-RecreateNeeded' {
  BeforeAll {
    $script:Old = 'C:\Users\anna\clawbook\austausch'
    $script:New = 'C:\Users\anna\clawbook\standard\austausch'
  }

  It 'leaves a container alone whose folder is the current one' {
    Test-RecreateNeeded $script:New $script:New '{}' $script:Old | Should -BeFalse
    Test-RecreateNeeded ($script:New + '\') $script:New.ToUpperInvariant() '{}' $script:Old | Should -BeFalse
  }

  It 'leaves an installation alone that has not moved yet' {
    Test-RecreateNeeded $script:Old $script:Old '{"Source":"C:\\Users\\anna\\clawbook\\austausch"}' $script:Old | Should -BeFalse
  }

  It 'asks for a new container after the folder moved' {
    Test-RecreateNeeded $script:Old $script:New '{}' $script:Old | Should -BeTrue
  }

  It 'asks for a new container that still names the former folder, whatever is recorded' {
    Test-RecreateNeeded $script:New $script:New '{"Source":"C:\\Users\\anna\\clawbook\\austausch"}' $script:Old | Should -BeTrue
  }

  It 'needs nothing for a book that has no record and no former folder' {
    Test-RecreateNeeded '' 'C:\Users\anna\clawbook\iot\austausch' '{}' '' | Should -BeFalse
  }
}

Describe 'SSH block of a book' {
  It 'is the block of an installation without books for the book "standard"' {
    $expected = @(
      '# >>> clawbook (verwaltet von clawbook.ps1 - nicht von Hand aendern)',
      'Host clawbook',
      '  HostName 127.0.0.1',
      '  Port 2222',
      '  User student',
      '  IdentityFile ~/.ssh/clawbook',
      '  IdentitiesOnly yes',
      '  StrictHostKeyChecking accept-new',
      '  UserKnownHostsFile ~/.ssh/known_hosts_clawbook',
      '# <<< clawbook'
    ) -join "`n"
    Get-SshBlock 'clawbook' 2222 | Should -BeExactly $expected
  }

  It 'has its own host, port, key and known-hosts file for another book' {
    $block = Get-SshBlock 'clawbook-iot' 2223
    $block | Should -Match '(?m)^Host clawbook-iot$'
    $block | Should -Match '(?m)^  Port 2223$'
    $block | Should -Match '(?m)^  IdentityFile ~/\.ssh/clawbook-iot$'
    $block | Should -Match '(?m)^  UserKnownHostsFile ~/\.ssh/known_hosts_clawbook-iot$'
  }
}

Describe 'Set-ConfigBlock and Remove-ConfigBlock' {
  BeforeAll {
    $script:Std = Get-SshMarks 'clawbook'
    $script:Iot = Get-SshMarks 'clawbook-iot'
    $script:StdBlock = Get-SshBlock 'clawbook' 2222
    $script:IotBlock = Get-SshBlock 'clawbook-iot' 2223
  }

  It 'writes the block into an empty file' {
    Set-ConfigBlock '' $script:Std.Begin $script:Std.End $script:StdBlock | Should -BeExactly ($script:StdBlock + "`n")
  }

  It 'appends the block and keeps what is there' {
    $text = "Host github.com`n  User git`n"
    $new = Set-ConfigBlock $text $script:Std.Begin $script:Std.End $script:StdBlock
    $new | Should -BeExactly ("Host github.com`n  User git`n`n" + $script:StdBlock + "`n")
  }

  It 'replaces its own block in place' {
    $text = "Host a`n`n" + $script:StdBlock + "`n`nHost b`n"
    $new = Set-ConfigBlock $text $script:Std.Begin $script:Std.End (Get-SshBlock 'clawbook' 2299)
    $new | Should -Match '(?m)^  Port 2299$'
    $new | Should -Not -Match '(?m)^  Port 2222$'
    $new | Should -Match '(?s)^Host a\n.*\nHost b\n$'
  }

  It 'does not change the result when run twice' {
    $once = Set-ConfigBlock "Host a`n" $script:Std.Begin $script:Std.End $script:StdBlock
    Set-ConfigBlock $once $script:Std.Begin $script:Std.End $script:StdBlock | Should -BeExactly $once
  }

  It 'keeps the blocks of the books apart, in either order' {
    $both = Set-ConfigBlock (Set-ConfigBlock '' $script:Iot.Begin $script:Iot.End $script:IotBlock) $script:Std.Begin $script:Std.End $script:StdBlock
    $both | Should -Match '(?m)^Host clawbook$'
    $both | Should -Match '(?m)^Host clawbook-iot$'
    # Rewriting "clawbook" must not swallow the block of "clawbook-iot" ...
    $again = Set-ConfigBlock $both $script:Std.Begin $script:Std.End (Get-SshBlock 'clawbook' 2299)
    $again | Should -Match '(?m)^Host clawbook-iot$'
    $again | Should -Match '(?m)^  Port 2223$'
    $again | Should -Match '(?m)^  Port 2299$'
    # ... and the other way round.
    $again2 = Set-ConfigBlock $both $script:Iot.Begin $script:Iot.End (Get-SshBlock 'clawbook-iot' 2255)
    $again2 | Should -Match '(?m)^  Port 2222$'
    $again2 | Should -Match '(?m)^  Port 2255$'
  }

  It 'does not end the block of "clawbook" at the end marker of "clawbook-iot"' {
    # A block of "clawbook" whose own end marker is missing, followed by
    # the complete block of another book: nothing matches, so the new block
    # is appended and the other book's block stays whole.
    $broken = ($script:StdBlock -replace '(?m)^# <<< clawbook$', '').TrimEnd() + "`n`n" + $script:IotBlock + "`n"
    $new = Set-ConfigBlock $broken $script:Std.Begin $script:Std.End $script:StdBlock
    $new | Should -Match '(?m)^# <<< clawbook-iot$'
    $new.EndsWith($script:StdBlock + "`n") | Should -BeTrue
  }

  It 'takes "$" in the block literally' {
    $block = $script:Std.Begin + "`n  ProxyCommand echo `$1 `$0 `${x}`n" + $script:Std.End
    $new = Set-ConfigBlock ($script:StdBlock + "`n") $script:Std.Begin $script:Std.End $block
    $new | Should -BeExactly ($block + "`n")
  }

  It 'removes only the block of the book thrown away' {
    $text = "Host a`n  User x`n`n" + $script:StdBlock + "`n`n" + $script:IotBlock + "`n"
    $new = Remove-ConfigBlock $text $script:Iot.Begin $script:Iot.End
    $new | Should -BeExactly ("Host a`n  User x`n`n" + $script:StdBlock + "`n")
    $new2 = Remove-ConfigBlock $text $script:Std.Begin $script:Std.End
    $new2 | Should -BeExactly ("Host a`n  User x`n`n" + $script:IotBlock + "`n")
  }

  It 'leaves a file without the block as it is' {
    $text = "Host a`r`n  User x`r`n"
    Remove-ConfigBlock $text $script:Iot.Begin $script:Iot.End | Should -BeExactly $text
  }

  It 'leaves an empty text when the block was all there was' {
    Remove-ConfigBlock ($script:IotBlock + "`n") $script:Iot.Begin $script:Iot.End | Should -BeExactly ''
  }
}

Describe 'books on disk' {
  BeforeEach {
    $script:Root = Import-Clawbook
    Mock -ModuleName ClawbookUnderTest Say { }
    $script:UserDir = Get-Setting 'UserDir'
  }

  It 'creates the book "standard" on a computer without clawbook' {
    Initialize-Books
    $books = @(Get-Books)
    $books.Count | Should -Be 1
    $books[0].Name | Should -Be 'standard'
    $books[0].Container | Should -Be 'clawbook'
    Test-Path (Join-Path $script:UserDir 'standard/buch.json') | Should -BeTrue
  }

  It 'does not rewrite an existing description' {
    $b = Get-BookProfile 'standard' 2244 3344
    Save-Book $b | Should -BeTrue
    Initialize-Books
    (Read-Book 'standard').SshPort | Should -Be 2244
  }

  It 'replaces an unreadable description of "standard" by the default' {
    New-TestFolder (Join-Path $script:UserDir 'standard')
    [IO.File]::WriteAllText((Join-Path $script:UserDir 'standard/buch.json'), '{ kaputt')
    Initialize-Books
    (Read-Book 'standard').Container | Should -Be 'clawbook'
  }

  It 'lists "standard" first, then by name, and skips what is no book' {
    Initialize-Books
    Save-Book (Get-BookProfile 'zeta' 2224 3392) | Should -BeTrue
    Save-Book (Get-BookProfile 'alpha' 2223 3391) | Should -BeTrue
    New-TestFolder (Join-Path $script:UserDir 'austausch') @('datei.txt')
    New-TestFolder (Join-Path $script:UserDir 'kaputt')
    [IO.File]::WriteAllText((Join-Path $script:UserDir 'kaputt/buch.json'), 'x')
    @(Get-Books | ForEach-Object { $_.Name }) | Should -Be @('standard', 'alpha', 'zeta')
  }

  It 'takes no buch.json in the former exchange folder for a book' {
    # That folder is writable from inside the container.
    Initialize-Books
    New-TestFolder (Join-Path $script:UserDir 'austausch')
    [IO.File]::WriteAllText((Join-Path $script:UserDir 'austausch/buch.json'),
      '{"format":1,"name":"austausch","container":"clawbook","volume":"clawbook-home","sshPort":2222,"rdpPort":3390,"sshHost":"id_ed25519"}')
    @(Get-Books | ForEach-Object { $_.Name }) | Should -Be @('standard')
    Read-Book 'austausch' | Should -BeNullOrEmpty
  }

  It 'prefers the former folder with content over an empty one in the book' {
    New-TestFolder (Join-Path $script:UserDir 'austausch') @('a.txt')
    New-TestFolder (Join-Path $script:UserDir 'standard/austausch')
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    Get-Setting 'ExchangeDir' | Should -Be (Join-Path $script:UserDir 'austausch')
  }

  It 'uses the folder in the book when both are empty' {
    New-TestFolder (Join-Path $script:UserDir 'austausch')
    New-TestFolder (Join-Path $script:UserDir 'standard/austausch')
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    Get-Setting 'ExchangeDir' | Should -Be (Join-Path $script:UserDir 'standard/austausch')
  }

  It 'creates a container without writing anything into the output' {
    Mock -ModuleName ClawbookUnderTest Ensure-Image { }
    Mock -ModuleName ClawbookUnderTest Ensure-Volume { }
    Mock -ModuleName ClawbookUnderTest Invoke-Wslc { @{ Code = 0; Out = '' } }
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    New-Container | Should -BeNullOrEmpty
  }

  It 'uses the folders in the book on a computer without clawbook' {
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    Get-Setting 'ExchangeDir' | Should -Be (Join-Path $script:UserDir 'standard/austausch')
    Get-Setting 'BackupDir' | Should -Be (Join-Path $script:UserDir 'standard/sicherungen')
    Test-Path (Get-Setting 'ExchangeDir') | Should -BeTrue
    Test-Path (Get-Setting 'BackupDir') | Should -BeTrue
    Test-Path (Join-Path $script:UserDir 'austausch') | Should -BeFalse
  }

  It 'goes on using the former folders until they have moved' {
    New-TestFolder (Join-Path $script:UserDir 'austausch') @('a.txt')
    New-TestFolder (Join-Path $script:UserDir 'sicherungen') @('home-1.tar')
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    Get-Setting 'ExchangeDir' | Should -Be (Join-Path $script:UserDir 'austausch')
    Get-Setting 'BackupDir' | Should -Be (Join-Path $script:UserDir 'sicherungen')
    Test-Path (Join-Path $script:UserDir 'standard/austausch') | Should -BeFalse
    # A container without a record was created with the former folder.
    Get-Setting 'ExchangeRecorded' | Should -Be (Join-Path $script:UserDir 'austausch')
  }

  It 'keeps all names for the book "standard"' {
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    Get-Setting 'Container' | Should -Be 'clawbook'
    Get-Setting 'Volume' | Should -Be 'clawbook-home'
    Get-Setting 'SshPort' | Should -Be 2222
    Get-Setting 'RdpPort' | Should -Be 3390
    Get-Setting 'SshHost' | Should -Be 'clawbook'
    Get-Setting 'KeyFile' | Should -Be (Join-Path (Get-Setting 'SshDir') 'clawbook')
    Get-Setting 'KnownHosts' | Should -Be (Join-Path (Get-Setting 'SshDir') 'known_hosts_clawbook')
    Get-Setting 'MarkBegin' | Should -BeExactly '# >>> clawbook (verwaltet von clawbook.ps1 - nicht von Hand aendern)'
    Get-Setting 'MarkEnd' | Should -BeExactly '# <<< clawbook'
  }

  It 'switches every setting to another book' {
    Initialize-Books
    New-TestFolder (Join-Path $script:UserDir 'austausch') @('a.txt')
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    Set-ActiveBook (Read-Book 'iot')
    Get-Setting 'BookName' | Should -Be 'iot'
    Get-Setting 'Container' | Should -Be 'clawbook-iot'
    Get-Setting 'Volume' | Should -Be 'clawbook-home-iot'
    Get-Setting 'SshPort' | Should -Be 2223
    Get-Setting 'RdpPort' | Should -Be 3391
    Get-Setting 'SshHost' | Should -Be 'clawbook-iot'
    Get-Setting 'KeyFile' | Should -Be (Join-Path (Get-Setting 'SshDir') 'clawbook-iot')
    Get-Setting 'MarkEnd' | Should -BeExactly '# <<< clawbook-iot'
    # Never the former folders of "standard", whatever lies there.
    Get-Setting 'ExchangeDir' | Should -Be (Join-Path $script:UserDir 'iot/austausch')
    Get-Setting 'BackupDir' | Should -Be (Join-Path $script:UserDir 'iot/sicherungen')
    Get-Setting 'ExchangeRecorded' | Should -Be ''
    Get-LastBook | Should -Be 'iot'
  }

  It 'passes the active book on to "wslc run"' {
    Initialize-Books
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    Set-ActiveBook (Read-Book 'iot')
    $a = @(Get-RunArguments 'img:1' $true)
    ($a -join ' ') | Should -Match '^run -d --name clawbook-iot --hostname clawbook-iot '
    $a | Should -Contain '127.0.0.1:2223:22'
    $a | Should -Contain '127.0.0.1:3391:3389'
    $a | Should -Contain 'clawbook-home-iot:/home/student'
    $a | Should -Contain ((Join-Path $script:UserDir 'iot/austausch') + ':/home/student/austausch')
    $a | Should -Contain 'CLAWBOOK_SSH_PORT=2223'
    $a | Should -Contain 'CLAWBOOK_BUCH=iot'
    $a[-1] | Should -Be 'img:1'
  }

  It 'leaves the host name out when it is switched off' {
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    $a = @(Get-RunArguments 'img:1' $false)
    $a | Should -Not -Contain '--hostname'
    ($a -join ' ') | Should -Match '^run -d --name clawbook -p 127\.0\.0\.1:2222:22 '
  }

  It 'starts with the book named by -Buch' {
    $script:Root = Import-Clawbook -Buch 'iot'
    Mock -ModuleName ClawbookUnderTest Say { }
    Initialize-Books
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    (Select-StartBook).Name | Should -Be 'iot'
  }

  It 'starts with the only book without asking' {
    Mock -ModuleName ClawbookUnderTest Read-Host { throw 'no question expected' }
    Initialize-Books
    (Select-StartBook).Name | Should -Be 'standard'
  }

  It 'takes the book used last when there is no console to ask on' {
    Mock -ModuleName ClawbookUnderTest Test-Interactive { $false }
    Initialize-Books
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    Set-ActiveBook (Read-Book 'iot')
    (Select-StartBook).Name | Should -Be 'iot'
  }

  It 'asks for the book as soon as there are two' {
    Mock -ModuleName ClawbookUnderTest Test-Interactive { $true }
    Mock -ModuleName ClawbookUnderTest Read-Host { '2' }
    Initialize-Books
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    (Select-StartBook).Name | Should -Be 'iot'
    Should -Invoke -ModuleName ClawbookUnderTest Read-Host -Times 1 -Exactly
  }

  It 'creates a new book with free ports' {
    Mock -ModuleName ClawbookUnderTest Read-Host { 'IoT ' }
    # 2223 is in use by another program.
    Mock -ModuleName ClawbookUnderTest Test-Port { param($Port) $Port -eq 2223 }
    Initialize-Books
    $b = New-Book
    $b.Name | Should -Be 'iot'
    $b.SshPort | Should -Be 2224
    $b.RdpPort | Should -Be 3391
    (Read-Book 'iot').Container | Should -Be 'clawbook-iot'
    # The next book gets the next ports.
    Mock -ModuleName ClawbookUnderTest Read-Host { 'zwei' }
    $c = New-Book
    $c.SshPort | Should -Be 2225
    $c.RdpPort | Should -Be 3392
  }

  It 'gives up creating a book on an empty name' {
    Mock -ModuleName ClawbookUnderTest Read-Host { '' }
    Initialize-Books
    New-Book | Should -BeNullOrEmpty
    @(Get-Books).Count | Should -Be 1
  }

  It 'never throws the book "standard" away' {
    Mock -ModuleName ClawbookUnderTest Read-Host { throw 'no question expected' }
    Mock -ModuleName ClawbookUnderTest Invoke-Wslc { throw 'no wslc call expected' }
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    Remove-ActiveBook | Should -BeFalse
    Read-Book 'standard' | Should -Not -BeNullOrEmpty
  }

  It 'keeps a book when its name is not confirmed' {
    Mock -ModuleName ClawbookUnderTest Read-Host { 'ja' }
    Mock -ModuleName ClawbookUnderTest Get-State { @{ Volume = $true; Exists = $true; Running = $false; Inspect = '' } }
    Mock -ModuleName ClawbookUnderTest Invoke-Wslc { throw 'no wslc call expected' }
    Initialize-Books
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    Set-ActiveBook (Read-Book 'iot')
    Remove-ActiveBook | Should -BeFalse
    Get-Setting 'BookName' | Should -Be 'iot'
    Read-Book 'iot' | Should -Not -BeNullOrEmpty
  }

  It 'throws a book away with everything that belongs to it' {
    Mock -ModuleName ClawbookUnderTest Read-Host { 'iot' }
    Mock -ModuleName ClawbookUnderTest Read-YesNo { $true }
    Mock -ModuleName ClawbookUnderTest Get-State { @{ Volume = $true; Exists = $true; Running = $false; Inspect = '' } }
    Mock -ModuleName ClawbookUnderTest Export-Home { }
    Mock -ModuleName ClawbookUnderTest Invoke-Wslc { @{ Code = 0; Out = '' } }
    Mock -ModuleName ClawbookUnderTest Set-KeyFileAccess { $true }
    Mock -ModuleName ClawbookUnderTest Test-TmuxHelperRunning { $false }
    Initialize-Books
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    Set-ActiveBook (Read-Book 'iot')
    $sshDir = Get-Setting 'SshDir'
    New-TestFolder $sshDir
    $std = Get-SshBlock 'clawbook' 2222
    [IO.File]::WriteAllText((Get-Setting 'SshConfig'), $std + "`n`n" + (Get-SshBlock 'clawbook-iot' 2223) + "`n")
    [IO.File]::WriteAllText((Get-Setting 'KeyFile'), 'key')
    [IO.File]::WriteAllText((Get-Setting 'KnownHosts'), 'hosts')
    $hosts = Get-Setting 'TmuxHelperHosts'
    New-TestFolder (Split-Path -Parent $hosts)
    [IO.File]::WriteAllText($hosts, '[{"ssh_target":"clawbook","display_name":"student@clawbook","last_used":"","use_count":3},{"ssh_target":"clawbook-iot","display_name":"student@clawbook-iot","last_used":"","use_count":0}]')
    [IO.File]::WriteAllText((Join-Path (Get-Setting 'ExchangeDir') 'datei.txt'), 'x')

    Remove-ActiveBook | Should -BeTrue

    Get-Setting 'BookName' | Should -Be 'standard'
    Test-Path (Join-Path $script:UserDir 'iot') | Should -BeFalse
    @(Get-Books | ForEach-Object { $_.Name }) | Should -Be @('standard')
    [IO.File]::ReadAllText((Join-Path $sshDir 'config')) | Should -BeExactly ($std + "`n")
    Test-Path (Join-Path $sshDir 'clawbook-iot') | Should -BeFalse
    Test-Path (Join-Path $sshDir 'known_hosts_clawbook-iot') | Should -BeFalse
    $left = @([IO.File]::ReadAllText($hosts) | ConvertFrom-Json)
    @($left | ForEach-Object { $_.ssh_target }) | Should -Be @('clawbook')
    $left[0].use_count | Should -Be 3
    # The backup offered before went to the book "standard", named after the book.
    Should -Invoke -ModuleName ClawbookUnderTest Export-Home -Times 1 -Exactly -ParameterFilter {
      $Target -like (Join-Path (Join-Path $script:UserDir 'standard/sicherungen') 'home-iot-*.tar') -and $NoRestart
    }
    Should -Invoke -ModuleName ClawbookUnderTest Invoke-Wslc -Times 1 -Exactly -ParameterFilter { ($args -join ' ') -eq 'volume rm clawbook-home-iot' }
  }

  It 'keeps the book when its home volume cannot be removed' {
    Mock -ModuleName ClawbookUnderTest Read-Host { 'iot' }
    Mock -ModuleName ClawbookUnderTest Read-YesNo { $false }
    Mock -ModuleName ClawbookUnderTest Get-State { @{ Volume = $true; Exists = $false; Running = $false; Inspect = '' } }
    Mock -ModuleName ClawbookUnderTest Invoke-Wslc { @{ Code = 1; Out = 'in use' } }
    Initialize-Books
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    Set-ActiveBook (Read-Book 'iot')
    Remove-ActiveBook | Should -BeFalse
    Read-Book 'iot' | Should -Not -BeNullOrEmpty
    Get-Setting 'BookName' | Should -Be 'iot'
  }
}

Describe 'Move-BookFolder' {
  BeforeEach {
    $script:Base = Join-Path ([IO.Path]::GetTempPath()) ('clawbook-move-' + [guid]::NewGuid().ToString('N'))
    $script:Src = Join-Path $script:Base 'austausch'
    $script:Dst = Join-Path $script:Base 'standard/austausch'
  }

  It 'has nothing to do without the folder' {
    (Move-BookFolder $script:Src $script:Dst).Done | Should -BeTrue
    Test-Path $script:Dst | Should -BeFalse
  }

  It 'moves the folder as a whole' {
    New-TestFolder $script:Src @('a.txt', 'b.txt')
    New-TestFolder (Join-Path $script:Src 'unter') @('c.txt')
    (Move-BookFolder $script:Src $script:Dst).Done | Should -BeTrue
    Test-Path $script:Src | Should -BeFalse
    Test-Path (Join-Path $script:Dst 'a.txt') | Should -BeTrue
    Test-Path (Join-Path $script:Dst 'unter/c.txt') | Should -BeTrue
  }

  It 'moves an empty folder too' {
    New-TestFolder $script:Src
    (Move-BookFolder $script:Src $script:Dst).Done | Should -BeTrue
    Test-Path $script:Src | Should -BeFalse
    Test-Path $script:Dst | Should -BeTrue
  }

  It 'replaces an empty folder at the target' {
    New-TestFolder $script:Src @('a.txt')
    New-TestFolder $script:Dst
    (Move-BookFolder $script:Src $script:Dst).Done | Should -BeTrue
    Test-Path (Join-Path $script:Dst 'a.txt') | Should -BeTrue
    Test-Path $script:Src | Should -BeFalse
  }

  It 'adds to a target that has content' {
    New-TestFolder $script:Src @('neu.txt')
    New-TestFolder $script:Dst @('alt.txt')
    (Move-BookFolder $script:Src $script:Dst).Done | Should -BeTrue
    Test-Path (Join-Path $script:Dst 'neu.txt') | Should -BeTrue
    Test-Path (Join-Path $script:Dst 'alt.txt') | Should -BeTrue
    Test-Path $script:Src | Should -BeFalse
  }

  It 'overwrites nothing: an entry whose name is taken stays where it is' {
    New-TestFolder $script:Src @('gleich.txt', 'neu.txt')
    New-TestFolder $script:Dst
    [IO.File]::WriteAllText((Join-Path $script:Dst 'gleich.txt'), 'am Ziel')
    $r = Move-BookFolder $script:Src $script:Dst
    $r.Done | Should -BeFalse
    $r.Error | Should -Not -BeNullOrEmpty
    [IO.File]::ReadAllText((Join-Path $script:Dst 'gleich.txt')) | Should -Be 'am Ziel'
    [IO.File]::ReadAllText((Join-Path $script:Src 'gleich.txt')) | Should -Be 'gleich.txt'
    Test-Path (Join-Path $script:Dst 'neu.txt') | Should -BeTrue
  }

  It 'can be repeated' {
    New-TestFolder $script:Src @('a.txt')
    (Move-BookFolder $script:Src $script:Dst).Done | Should -BeTrue
    (Move-BookFolder $script:Src $script:Dst).Done | Should -BeTrue
    Test-Path (Join-Path $script:Dst 'a.txt') | Should -BeTrue
  }
}

Describe 'Invoke-BookMigration' {
  BeforeEach {
    $script:Root = Import-Clawbook
    Mock -ModuleName ClawbookUnderTest Say { }
    Mock -ModuleName ClawbookUnderTest Test-Interactive { $true }
    Mock -ModuleName ClawbookUnderTest Save-Stand { }
    Mock -ModuleName ClawbookUnderTest Stop-Clawbook { }
    Mock -ModuleName ClawbookUnderTest Remove-ClawbookContainer { }
    Mock -ModuleName ClawbookUnderTest Start-Clawbook { }
    Mock -ModuleName ClawbookUnderTest Get-KeepImage { 'img:alt' }
    $script:UserDir = Get-Setting 'UserDir'
    $script:OldEx = Join-Path $script:UserDir 'austausch'
    $script:OldBk = Join-Path $script:UserDir 'sicherungen'
    $script:NewEx = Join-Path $script:UserDir 'standard/austausch'
    $script:NewBk = Join-Path $script:UserDir 'standard/sicherungen'
    New-TestFolder $script:OldEx @('a.txt')
    New-TestFolder $script:OldBk @('home-2026-11-01-080000.tar')
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
  }

  It 'moves both folders and has the running container created anew' {
    Mock -ModuleName ClawbookUnderTest Read-YesNo { $true }
    Mock -ModuleName ClawbookUnderTest Get-State { @{ Volume = $true; Exists = $true; Running = $true; Inspect = '' } }
    Invoke-BookMigration
    Test-Path $script:OldEx | Should -BeFalse
    Test-Path $script:OldBk | Should -BeFalse
    Test-Path (Join-Path $script:NewEx 'a.txt') | Should -BeTrue
    Test-Path (Join-Path $script:NewBk 'home-2026-11-01-080000.tar') | Should -BeTrue
    Get-Setting 'ExchangeDir' | Should -Be $script:NewEx
    Get-Setting 'BackupDir' | Should -Be $script:NewBk
    Should -Invoke -ModuleName ClawbookUnderTest Save-Stand -Times 1 -Exactly
    Should -Invoke -ModuleName ClawbookUnderTest Stop-Clawbook -Times 1 -Exactly
    Should -Invoke -ModuleName ClawbookUnderTest Start-Clawbook -Times 1 -Exactly -ParameterFilter { $NoBox -and $UseImage -eq 'img:alt' }
    # The record still names the former folder: that is what makes
    # Start-Clawbook create the container anew.
    Test-RecreateNeeded (Get-Setting 'ExchangeRecorded') (Get-Setting 'ExchangeDir') '' $script:OldEx | Should -BeTrue
  }

  It 'asks with the default "no" in test mode' {
    Set-Setting 'TestMode' $true
    Mock -ModuleName ClawbookUnderTest Read-YesNo { $DefaultYes }
    Mock -ModuleName ClawbookUnderTest Get-State { throw 'no wslc call expected' }
    Invoke-BookMigration
    Test-Path (Join-Path $script:OldEx 'a.txt') | Should -BeTrue
    Should -Invoke -ModuleName ClawbookUnderTest Read-YesNo -Times 1 -Exactly -ParameterFilter { -not $DefaultYes }
  }

  It 'changes nothing when the user declines' {
    Mock -ModuleName ClawbookUnderTest Read-YesNo { $false }
    Mock -ModuleName ClawbookUnderTest Get-State { throw 'no wslc call expected' }
    Invoke-BookMigration
    Test-Path (Join-Path $script:OldEx 'a.txt') | Should -BeTrue
    Test-Path $script:NewEx | Should -BeFalse
    Get-Setting 'ExchangeDir' | Should -Be $script:OldEx
    Get-Setting 'BackupDir' | Should -Be $script:OldBk
    Should -Invoke -ModuleName ClawbookUnderTest Start-Clawbook -Times 0 -Exactly
  }

  It 'does not ask when a single action runs' {
    Set-Setting 'Action' 'vscode'
    Mock -ModuleName ClawbookUnderTest Read-YesNo { throw 'no question expected' }
    Invoke-BookMigration
    Get-Setting 'ExchangeDir' | Should -Be $script:OldEx
  }

  It 'does not ask while another book is active' {
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    Set-ActiveBook (Read-Book 'iot')
    Mock -ModuleName ClawbookUnderTest Read-YesNo { throw 'no question expected' }
    Invoke-BookMigration
    Test-Path (Join-Path $script:OldEx 'a.txt') | Should -BeTrue
  }

  It 'leaves a stopped container alone until its folder really moved' {
    Mock -ModuleName ClawbookUnderTest Read-YesNo { $true }
    Mock -ModuleName ClawbookUnderTest Get-State { @{ Volume = $true; Exists = $false; Running = $false; Inspect = '' } }
    Invoke-BookMigration
    Test-Path (Join-Path $script:NewEx 'a.txt') | Should -BeTrue
    Should -Invoke -ModuleName ClawbookUnderTest Stop-Clawbook -Times 0 -Exactly
    Should -Invoke -ModuleName ClawbookUnderTest Start-Clawbook -Times 0 -Exactly
  }

  It 'keeps using the former folder when it cannot be moved, and breaks nothing' {
    Mock -ModuleName ClawbookUnderTest Read-YesNo { $true }
    Mock -ModuleName ClawbookUnderTest Get-State { @{ Volume = $true; Exists = $true; Running = $true; Inspect = '' } }
    # A file in the folder is open: the rename fails, both times.
    # Everything else (the backups) really moves.
    Mock -ModuleName ClawbookUnderTest Move-BookFolder {
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Target) | Out-Null
      [IO.Directory]::Move($Source, $Target)
      @{ Done = $true; Error = '' }
    }
    Mock -ModuleName ClawbookUnderTest Move-BookFolder { @{ Done = $false; Error = 'in Benutzung' } } -ParameterFilter { $Source -like '*austausch' }
    Invoke-BookMigration
    Test-Path (Join-Path $script:OldEx 'a.txt') | Should -BeTrue
    Test-Path $script:NewEx | Should -BeFalse
    Get-Setting 'ExchangeDir' | Should -Be $script:OldEx
    # The backups are not held by the container and did move.
    Get-Setting 'BackupDir' | Should -Be $script:NewBk
    # Second try after removing the container, which is then created anew
    # with the image it had and the folder it had.
    Should -Invoke -ModuleName ClawbookUnderTest Move-BookFolder -Times 2 -Exactly -ParameterFilter { $Source -like '*austausch' }
    Should -Invoke -ModuleName ClawbookUnderTest Remove-ClawbookContainer -Times 1 -Exactly
    Should -Invoke -ModuleName ClawbookUnderTest Start-Clawbook -Times 1 -Exactly -ParameterFilter { $NoBox -and $UseImage -eq 'img:alt' }
    Test-RecreateNeeded (Get-Setting 'ExchangeRecorded') (Get-Setting 'ExchangeDir') '' $script:OldEx | Should -BeFalse
  }

  It 'removes a former folder silently that an older script version left empty' {
    New-TestFolder $script:NewEx @('schon-da.txt')
    New-TestFolder $script:NewBk
    Get-ChildItem -LiteralPath $script:OldEx | ForEach-Object { [IO.File]::Delete($_.FullName) }
    Get-ChildItem -LiteralPath $script:OldBk | ForEach-Object { [IO.File]::Delete($_.FullName) }
    Mock -ModuleName ClawbookUnderTest Read-YesNo { throw 'no question expected' }
    Invoke-BookMigration
    Test-Path $script:OldEx | Should -BeFalse
    Test-Path $script:OldBk | Should -BeFalse
    Get-Setting 'ExchangeDir' | Should -Be $script:NewEx
  }
}

Describe 'Start-Clawbook after the exchange folder moved' {
  BeforeEach {
    $script:Root = Import-Clawbook
    Mock -ModuleName ClawbookUnderTest Say { }
    Mock -ModuleName ClawbookUnderTest Save-Stand { }
    Mock -ModuleName ClawbookUnderTest Assert-PortsFree { }
    Mock -ModuleName ClawbookUnderTest Wait-Ssh { }
    Mock -ModuleName ClawbookUnderTest Set-Ssh { }
    Mock -ModuleName ClawbookUnderTest Show-Connect { }
    Mock -ModuleName ClawbookUnderTest Ensure-Image { }
    Mock -ModuleName ClawbookUnderTest Ensure-HelperImage { }
    Mock -ModuleName ClawbookUnderTest Ensure-Volume { }
    $script:UserDir = Get-Setting 'UserDir'
    $script:Calls = New-Object Collections.ArrayList
    $calls = $script:Calls
    # A container that exists until it is removed, and runs after "run".
    $world = @{ Exists = $true; Running = $true }
    Mock -ModuleName ClawbookUnderTest Invoke-Wslc {
      $line = $args -join ' '
      [void]$calls.Add($line)
      if ($line -like 'rm -f *') { $world.Exists = $false; $world.Running = $false }
      if ($line -like 'stop *') { $world.Running = $false }
      if ($line -like 'run *') { $world.Exists = $true; $world.Running = $true }
      if ($line -like 'inspect *') {
        if ($world.Exists) { return @{ Code = 0; Out = '{"Id":"1","Image":"ghcr.io/x/y:v1","State":{"Running":' + "$($world.Running)".ToLower() + '}}' } }
        return @{ Code = 1; Out = '' }
      }
      return @{ Code = 0; Out = '' }
    }.GetNewClosure()
  }

  It 'creates the container anew with the image it had, and records the new folder' {
    New-TestFolder (Join-Path $script:UserDir 'standard/austausch') @('a.txt')
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    Start-Clawbook -NoBox
    $lines = @($script:Calls)
    $lines | Should -Contain 'stop clawbook'
    $lines | Should -Contain 'rm -f clawbook'
    $run = @($lines | Where-Object { $_ -like 'run *' })
    $run.Count | Should -Be 1
    $run[0] | Should -BeLike ('*' + (Join-Path $script:UserDir 'standard/austausch') + ':/home/student/austausch*')
    $run[0] | Should -BeLike '* ghcr.io/x/y:v1'
    $lines | Should -Not -Contain 'volume rm clawbook-home'
    (Read-Book 'standard').Exchange | Should -Be (Join-Path $script:UserDir 'standard/austausch')
    Should -Invoke -ModuleName ClawbookUnderTest Save-Stand -Times 1 -Exactly
    Should -Invoke -ModuleName ClawbookUnderTest Show-Connect -Times 0 -Exactly

    # The next start finds everything in place.
    $script:Calls.Clear()
    Set-ActiveBook (Read-Book 'standard')
    Start-Clawbook
    @($script:Calls | Where-Object { $_ -like 'run *' -or $_ -like 'rm *' }).Count | Should -Be 0
    Should -Invoke -ModuleName ClawbookUnderTest Show-Connect -Times 1 -Exactly
  }

  It 'does not touch the container of an installation that has not moved' {
    New-TestFolder (Join-Path $script:UserDir 'austausch') @('a.txt')
    Initialize-Books
    Set-ActiveBook (Read-Book 'standard')
    Start-Clawbook
    @($script:Calls | Where-Object { $_ -like 'run *' -or $_ -like 'rm *' -or $_ -like 'stop *' }).Count | Should -Be 0
  }
}
