param(
  [switch]$Now,
  [string]$OutputFile,
  [string]$FlutterSdk = (Join-Path $env:LOCALAPPDATA 'WorkSpaceBuild/flutter-3.47.8/flutter')
)
$ErrorActionPreference = 'Stop'
$workspace = Split-Path -Parent $PSScriptRoot
$toolHome = Join-Path $env:LOCALAPPDATA 'WorkSpaceBuild'
$stage = Join-Path $toolHome 'engineering-dependencies'
$flutter = Join-Path $FlutterSdk 'bin/flutter.bat'
$dart = Join-Path $FlutterSdk 'bin/cache/dart-sdk/bin/dart.exe'
if (!(Test-Path -LiteralPath $dart)) { throw 'Flutter SDK is required; pass -FlutterSdk.' }
$env:PUB_CACHE = Join-Path $toolHome 'pub-cache'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:CI = 'true'
$lockfile = Join-Path $workspace 'apps/atlas/pubspec.lock'
$packages = Join-Path $stage '.dart_tool/package_config.json'
$stagedLock = Join-Path $stage 'pubspec.lock'
if (!(Test-Path -LiteralPath $packages) -or
    !(Test-Path -LiteralPath $stagedLock) -or
    (Get-FileHash -LiteralPath $lockfile).Hash -ne (Get-FileHash -LiteralPath $stagedLock).Hash) {
  New-Item -ItemType Directory -Path $stage -Force | Out-Null
  Copy-Item -LiteralPath (Join-Path $workspace 'apps/atlas/pubspec.yaml'), $lockfile -Destination $stage -Force
  Push-Location $stage
  try {
    & $flutter --suppress-analytics pub get --enforce-lockfile --offline
    if ($LASTEXITCODE -ne 0) { throw 'Engineering updater dependencies are unavailable.' }
  } finally { Pop-Location }
}
$entrypoint = Join-Path $workspace 'apps/atlas/tool/refresh_engineering_digest.dart'
$options = @()
if ($OutputFile) { $options += $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFile) }
if ($Now) { $options += '--now' }
Push-Location $workspace
try {
  & $dart "--packages=$packages" $entrypoint @options
  if ($LASTEXITCODE -ne 0) { throw 'Engineering digest update did not complete.' }
} finally { Pop-Location }
