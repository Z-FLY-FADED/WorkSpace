param(
  [switch]$Now,
  [string]$OutputFile,
  [string]$FlutterSdk
)
$ErrorActionPreference = 'Stop'
$workspace = Split-Path -Parent $PSScriptRoot
$appPath = Join-Path $workspace 'apps/atlas'
$toolPaths = Join-Path $workspace '.runtime/toolchains/paths.json'
$saved = if (Test-Path -LiteralPath $toolPaths) {
  Get-Content -LiteralPath $toolPaths -Raw -Encoding UTF8 | ConvertFrom-Json
}
$buildTools = Join-Path $env:LOCALAPPDATA 'WorkSpaceBuild'
if (!$FlutterSdk) {
  $command = Get-Command flutter.bat -ErrorAction SilentlyContinue
  $commandSdk = if ($command) { Split-Path -Parent (Split-Path -Parent $command.Source) }
  $FlutterSdk = @(
    $env:FLUTTER_ROOT
    (Join-Path $buildTools 'flutter-3.47.8/flutter')
    $saved.flutter
    $commandSdk
  ) | Where-Object {
    $_ -and (Test-Path -LiteralPath (Join-Path $_ 'bin/cache/dart-sdk/bin/dart.exe'))
  } | Select-Object -First 1
}
if (!$FlutterSdk) { throw 'Flutter SDK is required. Pass -FlutterSdk if it is installed outside the build tools directory.' }

$dart = Join-Path $FlutterSdk 'bin/cache/dart-sdk/bin/dart.exe'
$flutter = Join-Path $FlutterSdk 'bin/flutter.bat'
$portableCache = Join-Path $buildTools 'pub-cache'
if (Test-Path -LiteralPath $portableCache) { $env:PUB_CACHE = $portableCache }
elseif (!$env:PUB_CACHE -and $saved.pubCache) { $env:PUB_CACHE = $saved.pubCache }
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:CI = 'true'

$manifest = Join-Path $appPath 'pubspec.yaml'
$lockfile = Join-Path $appPath 'pubspec.lock'
$stageKey = (Get-FileHash -LiteralPath $lockfile).Hash.Substring(0, 16)
$stage = Join-Path $buildTools "career-dependencies-$stageKey"
$packages = Join-Path $stage '.dart_tool/package_config.json'
if (!(Test-Path -LiteralPath $packages)) {
  New-Item -ItemType Directory -Path $stage -Force | Out-Null
  Copy-Item -LiteralPath $manifest, $lockfile -Destination $stage -Force
  Push-Location $stage
  try {
    & $flutter --suppress-analytics pub get --enforce-lockfile --offline | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'Career updater dependencies are unavailable in the Flutter package cache.' }
  } finally { Pop-Location }
}

$arguments = @()
if ($OutputFile) { $arguments += $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFile) }
if ($Now) { $arguments += '--now' }
$entrypoint = Join-Path $appPath 'tool/refresh_career_snapshot.dart'
Push-Location $workspace
try {
  & $dart "--packages=$packages" $entrypoint @arguments
  if ($LASTEXITCODE -ne 0) { throw 'Career snapshot has no successful sources. See the source statuses above.' }
} finally { Pop-Location }
