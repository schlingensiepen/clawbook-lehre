# Loads the functions and settings of ../clawbook.ps1 for the tests without
# running the script: its function definitions and top-level assignments
# are taken from the syntax tree and put into a module "ClawbookUnderTest".
# Inside the module "$script:" is the module's own scope, exactly as it is
# the script's scope in a real run, so functions that switch settings (the
# active book) behave the same.
#
# Usage in a test file:
#   BeforeAll { . $PSScriptRoot/Import-Clawbook.ps1; $Root = Import-Clawbook }
#   InModuleScope ClawbookUnderTest { ... }
#
# Import-Clawbook points the profile folders the script uses
# (%USERPROFILE%, %LOCALAPPDATA%, %APPDATA%) at a new temporary folder and
# returns that folder; nothing outside of it is touched.

function Get-ClawbookScriptPath {
  return (Join-Path (Split-Path -Parent $PSScriptRoot) 'clawbook.ps1')
}

function Import-Clawbook {
  param([string]$Buch = '', [string]$Action = '')
  $root = Join-Path ([IO.Path]::GetTempPath()) ('clawbook-test-' + [guid]::NewGuid().ToString('N'))
  foreach ($n in @('profile', 'local', 'roaming')) { New-Item -ItemType Directory -Force -Path (Join-Path $root $n) | Out-Null }
  $env:USERPROFILE = Join-Path $root 'profile'
  $env:LOCALAPPDATA = Join-Path $root 'local'
  $env:APPDATA = Join-Path $root 'roaming'
  $env:CLAWBOOK_NOPAUSE = '1'
  $env:CLAWBOOK_REF = ''

  $tokens = $null; $errors = $null
  $ast = [Management.Automation.Language.Parser]::ParseFile((Get-ClawbookScriptPath), [ref]$tokens, [ref]$errors)
  if ($errors.Count -gt 0) { throw "clawbook.ps1 does not parse: $($errors[0].Message)" }
  $parts = @(
    # The script's parameters with the values of this test run.
    "`$Action = '$Action'",
    "`$Image = 'ghcr.io/schlingensiepen/clawbook-lehre:latest'",
    "`$File = ''",
    "`$Kurs = ''",
    "`$Buch = '$Buch'"
  )
  foreach ($st in $ast.EndBlock.Statements) {
    if ($st -is [Management.Automation.Language.FunctionDefinitionAst] -or
      $st -is [Management.Automation.Language.AssignmentStatementAst]) {
      $parts += $st.Extent.Text
    }
  }
  $parts += 'Export-ModuleMember -Function * -Variable *'
  Remove-Module ClawbookUnderTest -Force -ErrorAction SilentlyContinue
  New-Module -Name ClawbookUnderTest -ScriptBlock ([scriptblock]::Create($parts -join "`n")) |
    Import-Module -Force -Global -DisableNameChecking
  # The folders the script creates when it starts.
  foreach ($n in @('AppDir', 'LogDir', 'UserDir', 'SshDir')) {
    New-Item -ItemType Directory -Force -Path (Get-Setting $n) | Out-Null
  }
  return $root
}

function Get-Setting([string]$Name) {
  # Current value of a script-level variable of clawbook.ps1.
  return (& (Get-Module ClawbookUnderTest) { param($n) Get-Variable -Name $n -ValueOnly -Scope Script } $Name)
}

function Set-Setting([string]$Name, $Value) {
  & (Get-Module ClawbookUnderTest) { param($n, $v) Set-Variable -Name $n -Value $v -Scope Script } $Name $Value
}
