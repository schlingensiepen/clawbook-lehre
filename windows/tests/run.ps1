# Runs the Pester tests of this folder (PowerShell 7 or Windows PowerShell
# 5.1, Pester 5). Exit code 0 if all tests pass.
#
#   pwsh -NoProfile -File windows/tests/run.ps1
#
# Without Pester 5 the script installs it for the current user.
param([string]$Verbosity = 'Detailed')

$ErrorActionPreference = 'Stop'
if (-not (Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version -ge [version]'5.0.0' })) {
  Install-Module -Name Pester -MinimumVersion 5.0.0 -Scope CurrentUser -Force -SkipPublisherCheck
}
Import-Module Pester -MinimumVersion 5.0.0

$config = New-PesterConfiguration
$config.Run.Path = $PSScriptRoot
$config.Run.Exit = $true
$config.Output.Verbosity = $Verbosity
Invoke-Pester -Configuration $config
