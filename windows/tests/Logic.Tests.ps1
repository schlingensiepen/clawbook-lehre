# Tests of the functions of clawbook.ps1 that only compute: text in, text
# or a decision out. Kept ASCII-only so Windows PowerShell 5.1 reads the
# file the same way.

BeforeAll {
  . $PSScriptRoot/Import-Clawbook.ps1
  $script:Root = Import-Clawbook
  Mock -ModuleName ClawbookUnderTest Say { }
}

Describe 'Hide-Secret' {
  It 'removes a private key block' {
    $text = "vorher`n-----BEGIN OPENSSH PRIVATE KEY-----`nAAAA`nBBBB`n-----END OPENSSH PRIVATE KEY-----`nnachher"
    $out = Hide-Secret $text
    $out | Should -Not -Match 'AAAA'
    $out | Should -Match '^vorher'
    $out | Should -Match 'nachher$'
  }

  It 'removes a key block that is cut off' {
    Hide-Secret "x -----BEGIN RSA PRIVATE KEY-----`nAAAA" | Should -Not -Match 'AAAA'
  }

  It 'leaves other text alone' {
    Hide-Secret 'ssh-ed25519 AAAA student@clawbook' | Should -Be 'ssh-ed25519 AAAA student@clawbook'
  }
}

Describe 'ConvertTo-ArgumentString' {
  It 'builds <Expected>' -ForEach @(
    @{ List = @('run', '-d'); Expected = 'run -d' }
    @{ List = @('a b'); Expected = '"a b"' }
    @{ List = @(''); Expected = '""' }
    @{ List = @('C:\Users\a b\'); Expected = '"C:\Users\a b\\"' }
    @{ List = @('say "hi"'); Expected = '"say \"hi\""' }
    @{ List = @('C:\plain\'); Expected = 'C:\plain\' }
  ) {
    ConvertTo-ArgumentString $List | Should -BeExactly $Expected
  }
}

Describe 'ConvertFrom-CliJson and ConvertFrom-CliJsonList' {
  It 'reads the object out of mixed output' {
    (ConvertFrom-CliJson "warning: x`n{`"schnittstelle`": 2}`n").schnittstelle | Should -Be 2
  }

  It 'returns nothing for text without an object' {
    ConvertFrom-CliJson 'kein json' | Should -BeNullOrEmpty
    ConvertFrom-CliJson '' | Should -BeNullOrEmpty
  }

  It 'reads a bare list' {
    $list = ConvertFrom-CliJsonList '[{"kennung":"a"},{"kennung":"b"}]' 'kurse'
    $list.Count | Should -Be 2
    $list[1].kennung | Should -Be 'b'
  }

  It 'reads a list inside an object' {
    $list = ConvertFrom-CliJsonList '{"kurse":[{"kennung":"a"}]}' 'kurse'
    $list.Count | Should -Be 1
  }

  It 'keeps an empty list apart from an unreadable answer' {
    $list = ConvertFrom-CliJsonList '[]' 'kurse'
    ($null -eq $list) | Should -BeFalse -Because 'an empty list is an answer'
    $list.Count | Should -Be 0
    ConvertFrom-CliJsonList 'Fehler' 'kurse' | Should -BeNullOrEmpty
  }
}

Describe 'image names' {
  It 'prefers a readable image name over an id' {
    Get-UsedImage '{"Image":"sha256:abc","Config":{"Image":"ghcr.io/x/y:v1"}}' | Should -Be 'ghcr.io/x/y:v1'
    Get-UsedImage '{"Image":"sha256:abc"}' | Should -Be 'sha256:abc'
    Get-UsedImage '{}' | Should -Be 'unbekannt'
  }

  It 'makes image names comparable' {
    ConvertTo-ImageKey 'Docker.io/Library/debian:trixie-slim' | Should -Be 'debian:trixie-slim'
    ConvertTo-ImageKey 'sha256:abc' | Should -Be ''
    ConvertTo-ImageKey 'unbekannt' | Should -Be ''
  }

  It 'offers the switch only for another image than :latest on a container with a different, readable image' {
    $state = @{ Exists = $true; Inspect = '{"Image":"ghcr.io/x/y:latest"}' }
    Test-ImageSwitch 'ghcr.io/x/y:v0.11.0-rc.1' $state | Should -BeTrue
    Test-ImageSwitch 'ghcr.io/x/y:latest' $state | Should -BeFalse
    Test-ImageSwitch 'ghcr.io/x/y:v0.11.0-rc.1' @{ Exists = $true; Inspect = '{"Image":"ghcr.io/x/y:v0.11.0-rc.1"}' } | Should -BeFalse
    Test-ImageSwitch 'ghcr.io/x/y:v0.11.0-rc.1' @{ Exists = $true; Inspect = '{"Image":"sha256:abc"}' } | Should -BeFalse
    Test-ImageSwitch 'ghcr.io/x/y:v0.11.0-rc.1' @{ Exists = $false; Inspect = '' } | Should -BeFalse
  }
}

Describe 'Test-ResolvConfBroken' {
  It 'recognises the name server 0.0.0.0' {
    Test-ResolvConfBroken "# generated`nnameserver 0.0.0.0`nsearch uni.example" | Should -BeTrue
    Test-ResolvConfBroken "  nameserver   0.0.0.0  `r`n" | Should -BeTrue
  }

  It 'accepts a working resolv.conf' {
    Test-ResolvConfBroken "nameserver 10.255.255.254`nsearch uni.example" | Should -BeFalse
    Test-ResolvConfBroken "nameserver 10.0.0.0.0" | Should -BeFalse
    Test-ResolvConfBroken '' | Should -BeFalse
  }
}

Describe 'Get-AccessPrincipals' {
  It 'puts the SID first, then the domain account, then the bare name' {
    Get-AccessPrincipals 'S-1-5-21-1-2-3-1001' 'UNI' 'anna' | Should -Be @('*S-1-5-21-1-2-3-1001', 'UNI\anna', 'anna')
  }

  It 'leaves out what is not known' {
    Get-AccessPrincipals '' '' 'anna' | Should -Be @('anna')
    Get-AccessPrincipals 'kein-sid' 'PC' 'anna' | Should -Be @('PC\anna', 'anna')
  }
}

Describe 'backup target' {
  It 'writes into the default folder without a target' {
    Resolve-BackupTarget '' $false 'D:\b' 'home-1.tar' | Should -Be ([IO.Path]::Combine('D:\b', 'home-1.tar'))
  }

  It 'keeps a file name as it is' {
    Resolve-BackupTarget 'E:\x\mein.tar' $false 'D:\b' 'home-1.tar' | Should -Be 'E:\x\mein.tar'
  }

  It 'puts a new file into an existing folder' {
    Resolve-BackupTarget 'E:\clawbook' $true 'D:\b' 'home-1.tar' | Should -Be ([IO.Path]::Combine('E:\clawbook', 'home-1.tar'))
  }

  It 'takes a trailing slash for a folder' {
    Resolve-BackupTarget 'E:\neu\' $false 'D:\b' 'home-1.tar' | Should -Be ([IO.Path]::Combine('E:\neu\', 'home-1.tar'))
    Resolve-BackupTarget 'E:/neu/' $false 'D:\b' 'home-1.tar' | Should -Be 'E:/neu/home-1.tar'
  }

  It 'asks again for <Typed> and then takes Enter' -ForEach @(
    @{ Typed = '5' }, @{ Typed = 'j' }, @{ Typed = 'sicherung' }, @{ Typed = '99999999999' }
  ) {
    Mock -ModuleName ClawbookUnderTest Say { }
    Mock -ModuleName ClawbookUnderTest Get-RemovableDrives { @(@{ Root = 'E:\'; Label = 'STICK'; Free = 1GB }) }
    $script:Answers = @($Typed, '')
    $script:Asked = 0
    Mock -ModuleName ClawbookUnderTest Read-Host { $script:Answers[$script:Asked++] }
    Read-BackupTarget | Should -Be ''
    $script:Asked | Should -Be 2
  }

  It 'turns the answer <Typed> into <Expected>' -ForEach @(
    @{ Typed = '1'; Expected = 'E:\clawbook\' }
    @{ Typed = 'F:'; Expected = 'F:\clawbook\' }
    @{ Typed = 'F:\'; Expected = 'F:\clawbook\' }
    @{ Typed = 'F:\ordner'; Expected = 'F:\ordner\' }
    @{ Typed = '"F:\mein ordner\"'; Expected = 'F:\mein ordner\' }
    @{ Typed = 'F:\x\home-1.tar'; Expected = 'F:\x\home-1.tar' }
    @{ Typed = '\\server\freigabe\x'; Expected = '\\server\freigabe\x\' }
  ) {
    Mock -ModuleName ClawbookUnderTest Say { }
    Mock -ModuleName ClawbookUnderTest Get-RemovableDrives { @(@{ Root = 'E:\'; Label = ''; Free = 1GB }) }
    Mock -ModuleName ClawbookUnderTest Read-Host { $Typed }
    Read-BackupTarget | Should -Be $Expected
  }

  It 'returns nothing when the user cancels with 0' {
    Mock -ModuleName ClawbookUnderTest Say { }
    Mock -ModuleName ClawbookUnderTest Get-RemovableDrives { @() }
    Mock -ModuleName ClawbookUnderTest Read-Host { '0' }
    Read-BackupTarget | Should -BeNullOrEmpty
    $null -eq (Read-BackupTarget) | Should -BeTrue
  }

  It 'lists the drives again after r' {
    Mock -ModuleName ClawbookUnderTest Say { }
    $script:Calls = 0
    Mock -ModuleName ClawbookUnderTest Get-RemovableDrives { $script:Calls++; if ($script:Calls -gt 1) { @(@{ Root = 'G:\'; Label = ''; Free = 1GB }) } else { @() } }
    $script:Answers = @('r', '1')
    $script:Asked = 0
    Mock -ModuleName ClawbookUnderTest Read-Host { $script:Answers[$script:Asked++] }
    Read-BackupTarget | Should -Be 'G:\clawbook\'
  }

  It 'counts only the regular backups of the book <Book> for cleaning up' -ForEach @(
    @{ Book = 'standard'; Own = 'home-2026-11-30-140000.tar'; Other = 'home-iot-2026-11-30-140000.tar' }
    @{ Book = 'iot'; Own = 'home-iot-2026-11-30-140000.tar'; Other = 'home-2026-11-30-140000.tar' }
  ) {
    $p = Get-OwnBackupPattern $Book
    $Own | Should -Match $p
    $Other | Should -Not -Match $p
    'home-abgabe.tar' | Should -Not -Match $p
  }

  It 'knows whether a path lies in the profile' {
    Test-PathInside 'C:\Users\anna\clawbook\standard\sicherungen\home-1.tar' 'C:\Users\anna' | Should -BeTrue
    Test-PathInside 'c:\users\ANNA\x.tar' 'C:\Users\anna\' | Should -BeTrue
    Test-PathInside 'C:\Users\anna' 'C:\Users\anna' | Should -BeTrue
    Test-PathInside 'C:\Users\annabell\x.tar' 'C:\Users\anna' | Should -BeFalse
    Test-PathInside 'E:\clawbook\home-1.tar' 'C:\Users\anna' | Should -BeFalse
    Test-PathInside 'E:\x' '' | Should -BeFalse
  }

  It 'picks the backups beyond the newest ones' {
    $now = Get-Date
    $files = 1..5 | ForEach-Object { [pscustomobject]@{ Name = "home-$_.tar"; LastWriteTime = $now.AddDays(-$_) } }
    @(Select-OldBackups $files 3 | ForEach-Object { $_.Name }) | Should -Be @('home-4.tar', 'home-5.tar')
    @(Select-OldBackups $files 5).Count | Should -Be 0
    @(Select-OldBackups @() 3).Count | Should -Be 0
  }
}

Describe 'ConvertFrom-DfOutput' {
  It 'reads used and size' {
    $df = ConvertFrom-DfOutput "       Used   1B-blocks`n 2147483648 98765432100`n"
    $df.Used | Should -Be 2147483648
    $df.Size | Should -Be 98765432100
  }

  It 'returns nothing for an error message' {
    ConvertFrom-DfOutput 'df: /home/student: No such file' | Should -BeNullOrEmpty
  }
}

Describe 'Get-ContinueCmd' {
  BeforeEach {
    $script:Root = Import-Clawbook
    foreach ($n in @('Action', 'File', 'Kurs', 'Buch')) { Set-Setting $n '' }
  }

  It 'starts the script again with the image' {
    $cmd = Get-ContinueCmd
    $cmd | Should -Match 'set CLAWBOOK_NEWWINDOW=1'
    $cmd | Should -Match '-File "%LOCALAPPDATA%\\clawbook\\clawbook\.ps1" -Image ghcr\.io/schlingensiepen/clawbook-lehre:latest\r\n$'
  }

  It 'keeps -Action together with -File' {
    Set-Setting 'Action' 'export'
    Set-Setting 'File' 'E:\sicherung\home 1.tar'
    Get-ContinueCmd | Should -Match ([regex]::Escape(' -Action export -File "E:\sicherung\home 1.tar"'))
  }

  It 'doubles a backslash at the end of the path, which would escape the quote' {
    Set-Setting 'Action' 'export'
    Set-Setting 'File' 'E:\'
    Get-ContinueCmd | Should -Match ([regex]::Escape(' -File "E:\\"'))
  }

  It 'gives up on a path that is not safe in a batch file' -ForEach @(
    @{ Path = 'E:\100%\x.tar' }, @{ Path = 'E:\a&b.tar' }, @{ Path = 'E:\a"b.tar' }, @{ Path = 'E:\a^b.tar' }
  ) {
    Set-Setting 'Action' 'export'
    Set-Setting 'File' $Path
    Get-ContinueCmd | Should -BeNullOrEmpty
  }

  It 'hands the course and a book other than "standard" on' {
    Set-Setting 'Action' 'vscode'
    Set-Setting 'Kurs' 'kurs-inf'
    Set-Setting 'BookName' 'iot'
    Get-ContinueCmd | Should -Match ' -Action vscode -Kurs kurs-inf -Buch iot\r\n$'
  }

  It 'does not name the book when there is only "standard"' {
    Get-ContinueCmd | Should -Not -Match '-Buch'
  }

  It 'gives up on an image name with other characters' {
    Set-Setting 'Image' 'x & del'
    Get-ContinueCmd | Should -BeNullOrEmpty
  }
}

Describe 'tmux-helper' {
  It 'is ready when the stored exe is the version named in the script' {
    Get-TmuxHelperStep $true $true $false | Should -Be 'ready'
    Get-TmuxHelperStep $true $true $true | Should -Be 'ready'
  }

  It 'keeps another version while it runs' {
    Get-TmuxHelperStep $true $false $true | Should -Be 'keep'
  }

  It 'downloads otherwise' {
    Get-TmuxHelperStep $false $false $false | Should -Be 'download'
    Get-TmuxHelperStep $true $false $false | Should -Be 'download'
  }

  It 'names a version and a SHA-256 for it' {
    Get-Setting 'TmuxHelperVersion' | Should -Match '^v\d+\.\d+\.\d+$'
    Get-Setting 'TmuxHelperSha256' | Should -Match '^[0-9a-f]{64}$'
  }

  It 'checks a file against a SHA-256, in either case of the digits' {
    $f = Join-Path $script:Root 'probe.bin'
    [IO.File]::WriteAllText($f, 'abc')
    $sha = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad'
    Test-FileSha256 $f $sha | Should -BeTrue
    Test-FileSha256 $f $sha.ToUpperInvariant() | Should -BeTrue
    Test-FileSha256 $f ('0' * 64) | Should -BeFalse
    Test-FileSha256 (Join-Path $script:Root 'fehlt.bin') $sha | Should -BeFalse
  }

  It 'finds a host in the list' {
    $list = @([pscustomobject]@{ ssh_target = 'clawbook' }, [pscustomobject]@{ ssh_target = 'clawbook-iot' })
    Test-TmuxHostListed $list 'clawbook-iot' | Should -BeTrue
    Test-TmuxHostListed $list 'clawbook-x' | Should -BeFalse
    Test-TmuxHostListed @() 'clawbook' | Should -BeFalse
  }

  It 'enters the host of the active book once and keeps the other entries' {
    $script:Root = Import-Clawbook
    Mock -ModuleName ClawbookUnderTest Say { }
    Mock -ModuleName ClawbookUnderTest Test-TmuxHelperRunning { $false }
    $hosts = Get-Setting 'TmuxHelperHosts'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $hosts) | Out-Null
    [IO.File]::WriteAllText($hosts, '[{"ssh_target":"server","display_name":"ich@server","last_used":"2026-11-01","use_count":7}]')
    Initialize-Books
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    Set-ActiveBook (Read-Book 'iot')
    Add-TmuxHelperHost
    Add-TmuxHelperHost
    $list = @([IO.File]::ReadAllText($hosts) | ConvertFrom-Json)
    @($list | ForEach-Object { $_.ssh_target }) | Should -Be @('server', 'clawbook-iot')
    $list[0].use_count | Should -Be 7
    $list[1].display_name | Should -Be 'student@clawbook-iot'
    Test-Path "$hosts.bak" | Should -BeTrue
  }
}

Describe 'Set-JsoncValues' {
  It 'sets a key in an empty file' {
    $new = Set-JsoncValues '' ([ordered]@{ 'update.mode' = 'none' })
    ($new | ConvertFrom-Json).'update.mode' | Should -Be 'none'
  }

  It 'changes a value and leaves comments, other settings and the layout alone' {
    $text = "{`n  // mein Kommentar`n  `"editor.fontSize`": 14,`n  `"update.mode`": `"default`", /* x */`n}`n"
    $new = Set-JsoncValues $text ([ordered]@{ 'update.mode' = 'none' })
    $new | Should -BeExactly "{`n  // mein Kommentar`n  `"editor.fontSize`": 14,`n  `"update.mode`": `"none`", /* x */`n}`n"
  }

  It 'adds a missing key with the indentation of the file' {
    $text = "{`n    `"a`": 1`n}`n"
    $new = Set-JsoncValues $text ([ordered]@{ b = $true })
    $new | Should -BeExactly "{`n    `"a`": 1,`n    `"b`": true`n}`n"
  }

  It 'adds a missing key to an object written in one line' {
    $new = Set-JsoncValues '{"a":1}' ([ordered]@{ b = 2; c = 'x' })
    $d = $new | ConvertFrom-Json
    $d.a | Should -Be 1
    $d.b | Should -Be 2
    $d.c | Should -Be 'x'
    (Set-JsoncValues '{}' ([ordered]@{ b = 2 }) | ConvertFrom-Json).b | Should -Be 2
  }

  It 'returns nothing for text that is no object' {
    Set-JsoncValues '[1, 2]' ([ordered]@{ a = 1 }) | Should -BeNullOrEmpty
    Set-JsoncValues '{ "a": ' ([ordered]@{ a = 1 }) | Should -BeNullOrEmpty
  }
}

Describe 'Add-RemotePlatform' {
  It 'creates the setting when it is missing' {
    $new = Add-RemotePlatform "{`n  `"a`": 1`n}`n" @('clawbook', 'clawbook-iot')
    $d = $new | ConvertFrom-Json
    $d.a | Should -Be 1
    $d.'remote.SSH.remotePlatform'.clawbook | Should -Be 'linux'
    $d.'remote.SSH.remotePlatform'.'clawbook-iot' | Should -Be 'linux'
  }

  It 'adds only the missing host and keeps the entries that are there' {
    $text = "{`n  `"remote.SSH.remotePlatform`": {`n    `"clawbook`": `"linux`",`n    `"mein-server`": `"macOS`"`n  },`n  `"z`": 2`n}`n"
    $new = Add-RemotePlatform $text @('clawbook', 'clawbook-iot')
    $d = $new | ConvertFrom-Json
    $d.'remote.SSH.remotePlatform'.'mein-server' | Should -Be 'macOS'
    $d.'remote.SSH.remotePlatform'.clawbook | Should -Be 'linux'
    $d.'remote.SSH.remotePlatform'.'clawbook-iot' | Should -Be 'linux'
    $d.z | Should -Be 2
  }

  It 'does not overwrite the platform a user set for a host' {
    $text = '{"remote.SSH.remotePlatform":{"clawbook-iot":"windows"}}'
    $d = Add-RemotePlatform $text @('clawbook-iot') | ConvertFrom-Json
    $d.'remote.SSH.remotePlatform'.'clawbook-iot' | Should -Be 'windows'
  }

  It 'changes nothing when every host has its entry' {
    $text = "{ // x`n  `"remote.SSH.remotePlatform`": { `"clawbook`": `"linux`" } }"
    Add-RemotePlatform $text @('clawbook') | Should -BeExactly $text
  }

  It 'keeps comments in the file' {
    $text = "{`n  // wichtig`n  `"remote.SSH.remotePlatform`": {`n    // meine Hosts`n    `"clawbook`": `"linux`"`n  }`n}`n"
    $new = Add-RemotePlatform $text @('clawbook-iot')
    $new | Should -Match '// wichtig'
    $new | Should -Match '// meine Hosts'
    $new | Should -Match '"clawbook-iot": "linux"'
  }

  It 'returns nothing for a file it cannot read' {
    Add-RemotePlatform '{ "a": ' @('clawbook') | Should -BeNullOrEmpty
  }

  It 'gives the pack the hosts of all books when the course settings are written' {
    $script:Root = Import-Clawbook
    Mock -ModuleName ClawbookUnderTest Say { }
    Initialize-Books
    Save-Book (Get-BookProfile 'iot' 2223 3391) | Should -BeTrue
    Set-ActiveBook (Read-Book 'standard')
    $pack = Join-Path $script:Root 'pack'
    $course = @{
      Container = @('ms-python.python')
      Settings  = [ordered]@{ 'update.mode' = 'none'; 'remote.SSH.remotePlatform' = [pscustomobject]@{ clawbook = 'linux' } }
    }
    Set-PackSettings $pack $course
    $file = Join-Path $pack 'data\user-data\User\settings.json'
    $d = [IO.File]::ReadAllText($file) | ConvertFrom-Json
    $d.'update.mode' | Should -Be 'none'
    $d.'remote.SSH.defaultExtensions' | Should -Be @('ms-python.python')
    $d.'remote.SSH.remotePlatform'.clawbook | Should -Be 'linux'
    $d.'remote.SSH.remotePlatform'.'clawbook-iot' | Should -Be 'linux'
    # The books still live where the script keeps them, not in the pack.
    Get-Setting 'UserDir' | Should -Be (Join-Path $env:USERPROFILE 'clawbook')
  }
}

Describe 'ConvertFrom-CourseJson' {
  BeforeAll {
    Mock -ModuleName ClawbookUnderTest Say { }
  }

  It 'reads a course description' {
    $text = '{"format":1,"kennung":"kurs-inf","titel":"Informatik","ordner":"/home/student/source/inf","windows":{"erweiterungen":["ms-vscode-remote.remote-ssh"]},"container":{"erweiterungen":["ms-python.python"]},"einstellungen":{"update.mode":"none"}}'
    $c = ConvertFrom-CourseJson $text 'kurs-inf'
    $c.Title | Should -Be 'Informatik'
    $c.Folder | Should -Be '/home/student/source/inf'
    $c.Windows | Should -Be @('ms-vscode-remote.remote-ssh')
    $c.Container | Should -Be @('ms-python.python')
    $c.Settings['update.mode'] | Should -Be 'none'
  }

  It 'skips a course whose description names an extension that is no plain id' {
    $text = '{"format":1,"kennung":"kurs-inf","windows":{"erweiterungen":["a.b & calc"]}}'
    ConvertFrom-CourseJson $text 'kurs-inf' | Should -BeNullOrEmpty
  }

  It 'skips a course whose description belongs to another id' {
    ConvertFrom-CourseJson '{"format":1,"kennung":"kurs-x"}' 'kurs-inf' | Should -BeNullOrEmpty
  }

  It 'falls back to the default folder for an unusual path' {
    (ConvertFrom-CourseJson '{"format":1,"kennung":"kurs-inf","ordner":"C:\\x"}' 'kurs-inf').Folder | Should -Be '/home/student/source'
  }
}

Describe 'Test-SameWindowsExtensions' {
  It 'is true when only the extensions for the container differ' {
    $old = '{"format":1,"kennung":"clawbook","windows":{"erweiterungen":["ms-vscode-remote.remote-ssh","a.b"]},"container":{"erweiterungen":["ms-python.python"]}}'
    Test-SameWindowsExtensions $old @('A.b', 'ms-vscode-remote.remote-ssh') | Should -BeTrue
  }

  It 'is false when a Windows-side extension was added or removed' {
    $old = '{"format":1,"kennung":"clawbook","windows":{"erweiterungen":["a.b"]}}'
    Test-SameWindowsExtensions $old @('a.b', 'c.d') | Should -BeFalse
    Test-SameWindowsExtensions $old @() | Should -BeFalse
  }

  It 'is false without a readable copy' {
    Test-SameWindowsExtensions '' @('a.b') | Should -BeFalse
    Test-SameWindowsExtensions 'no json' @('a.b') | Should -BeFalse
  }

  It 'is true when neither side names an extension' {
    Test-SameWindowsExtensions '{"format":1,"kennung":"clawbook"}' @() | Should -BeTrue
  }
}
