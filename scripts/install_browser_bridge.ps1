param([Parameter(Mandatory=$true)][ValidatePattern('^[a-p]{32}$')][string]$ExtensionId,
      [string]$AppRoot = (Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference = 'Stop'
$HostPath = Join-Path $AppRoot 'native_messaging\host.exe'
if (!(Test-Path $HostPath)) { throw "Host non trovato: $HostPath. Esegui build_windows.ps1." }
$ManifestPath = Join-Path $AppRoot 'native_messaging\com.flpasswordmanager.bridge.installed.json'
$Manifest = @{
  name = 'com.flpasswordmanager.bridge'
  description = 'ButterFlack browser bridge'
  path = $HostPath
  type = 'stdio'
  allowed_origins = @("chrome-extension://$ExtensionId/")
}
[System.IO.File]::WriteAllText($ManifestPath, ($Manifest | ConvertTo-Json), (New-Object System.Text.UTF8Encoding($false)))
$Key = 'HKCU:\Software\Google\Chrome\NativeMessagingHosts\com.flpasswordmanager.bridge'
New-Item -Path $Key -Force | Out-Null
Set-Item -Path $Key -Value $ManifestPath
Write-Host 'Native Messaging configurato per Chrome (utente corrente).'
