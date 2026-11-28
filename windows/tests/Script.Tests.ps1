# Static checks of the script files: things that only break under Windows
# PowerShell 5.1 or at run time and that no parse check on PowerShell 7 finds.

BeforeAll {
  . $PSScriptRoot/Import-Clawbook.ps1
  $script:MainPath = Get-ClawbookScriptPath
  $script:EntryPath = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'get-clawbook.ps1'
  $script:Tokens = $null
  $errors = $null
  $script:Ast = [Management.Automation.Language.Parser]::ParseFile($script:MainPath, [ref]$script:Tokens, [ref]$errors)
  $script:ParseErrors = $errors
}

Describe 'clawbook.ps1 as a file' {
  It 'parses without errors' {
    $script:ParseErrors.Count | Should -Be 0
  }

  It 'starts with a UTF-8 byte order mark (Windows PowerShell 5.1 reads it as ANSI otherwise)' {
    $bytes = [IO.File]::ReadAllBytes($script:MainPath)
    ($bytes[0], $bytes[1], $bytes[2]) | Should -Be (0xEF, 0xBB, 0xBF)
  }

  It 'has no string that a typographic quote opens or closes' {
    # PowerShell reads the typographic quotes as string delimiters: inside
    # "..." a German quote ends the string. Such a string shows up as a
    # token that does not begin and end with the plain quote.
    $bad = foreach ($t in $script:Tokens) {
      $text = $t.Extent.Text
      if ($t.Kind -eq 'StringExpandable' -and ($text[0] -ne '"' -or $text[-1] -ne '"')) { "line $($t.Extent.StartLineNumber): $text" }
      if ($t.Kind -eq 'StringLiteral' -and ($text[0] -ne "'" -or $text[-1] -ne "'")) { "line $($t.Extent.StartLineNumber): $text" }
    }
    $bad | Should -BeNullOrEmpty
  }

  It 'uses no syntax newer than Windows PowerShell 5.1' {
    $kinds = @($script:Tokens | ForEach-Object { "$($_.Kind)" } | Sort-Object -Unique)
    foreach ($k in @('QuestionQuestion', 'QuestionQuestionEquals', 'QuestionDot', 'QuestionLBracket', 'AndAnd', 'OrOr', 'QuestionMark')) {
      $kinds | Should -Not -Contain $k
    }
  }

  It 'has no local variable named like a script-level variable' {
    # PowerShell resolves variables through the callers (and ignores case):
    # a local $testMode in a menu function hides the script's $TestMode
    # from every function called from there.
    $top = @{}
    foreach ($st in $script:Ast.EndBlock.Statements) {
      if ($st -is [Management.Automation.Language.AssignmentStatementAst] -and
        $st.Left -is [Management.Automation.Language.VariableExpressionAst]) {
        $top[$st.Left.VariablePath.UserPath.ToLowerInvariant()] = $true
      }
    }
    foreach ($p in $script:Ast.ParamBlock.Parameters) { $top[$p.Name.VariablePath.UserPath.ToLowerInvariant()] = $true }
    # Set on purpose for the duration of one call.
    $top = $top.Keys | Where-Object { @('erroractionpreference', 'progresspreference') -notcontains $_ }

    $bad = New-Object Collections.ArrayList
    $functions = $script:Ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] }, $true)
    foreach ($f in $functions) {
      $names = New-Object Collections.ArrayList
      if ($f.Parameters) { foreach ($p in $f.Parameters) { [void]$names.Add($p.Name) } }
      if ($f.Body.ParamBlock) { foreach ($p in $f.Body.ParamBlock.Parameters) { [void]$names.Add($p.Name) } }
      foreach ($a in $f.Body.FindAll({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] }, $true)) {
        $left = $a.Left
        if ($left -is [Management.Automation.Language.ConvertExpressionAst]) { $left = $left.Child }
        if ($left -is [Management.Automation.Language.VariableExpressionAst]) { [void]$names.Add($left) }
      }
      foreach ($l in $f.Body.FindAll({ param($n) $n -is [Management.Automation.Language.ForEachStatementAst] }, $true)) { [void]$names.Add($l.Variable) }
      foreach ($v in $names) {
        $path = $v.VariablePath
        if ($path.IsScript -or $path.IsGlobal -or $path.DriveName) { continue }
        if ($top -contains $path.UserPath.ToLowerInvariant()) { [void]$bad.Add("$($f.Name): `$$($path.UserPath) (line $($v.Extent.StartLineNumber))") }
      }
    }
    $bad | Should -BeNullOrEmpty
  }

  It 'ends the way get-clawbook.ps1 expects of a complete download' {
    [IO.File]::ReadAllText($script:MainPath) | Should -Match 'Unerwarteter Fehler[^\r\n]*\r?\n\}\s*\z'
    [IO.File]::ReadAllText($script:EntryPath) | Should -Match ([regex]::Escape("'Unerwarteter Fehler[^\r\n]*\r?\n\}\s*\z'"))
  }

  It 'names no internal register numbers' {
    [IO.File]::ReadAllText($script:MainPath) | Should -Not -Match '\b(DEC|REQ|REP|IDEA|BR|REC)-\d{3,}\b'
  }
}

Describe 'get-clawbook.ps1 as a file' {
  It 'is plain ASCII (it runs through "irm | iex")' {
    $bytes = [IO.File]::ReadAllBytes($script:EntryPath)
    @($bytes | Where-Object { $_ -gt 127 }).Count | Should -Be 0
  }

  It 'parses without errors' {
    $t = $null; $e = $null
    [void][Management.Automation.Language.Parser]::ParseFile($script:EntryPath, [ref]$t, [ref]$e)
    $e.Count | Should -Be 0
  }

  It 'hands every parameter of clawbook.ps1 on that has an environment variable' {
    $text = [IO.File]::ReadAllText($script:EntryPath)
    foreach ($pair in @(@('CLAWBOOK_ACTION', '-Action'), @('CLAWBOOK_IMAGE', '-Image'), @('CLAWBOOK_KURS', '-Kurs'), @('CLAWBOOK_BUCH', '-Buch'))) {
      $text | Should -Match ([regex]::Escape("'$($pair[1])', `$env:$($pair[0])"))
    }
  }
}
