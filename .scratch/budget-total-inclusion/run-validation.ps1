param(
  [ValidateSet('Tests','Android')][string]$Mode = 'Tests',
  [string[]]$TestFiles = @()
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
$projectRoot = (Resolve-Path "$PSScriptRoot\..\..").Path
$runtimeRoot = 'C:\Users\di020\AppData\Local\Temp\mlb-budget-validation'
$sdkRoot = "$runtimeRoot\flutter"
$env:FLUTTER_ROOT = $sdkRoot
$env:GRADLE_USER_HOME = "$runtimeRoot\gradle"
$env:GRADLE_RO_DEP_CACHE = 'C:\Users\di020\.gradle\caches'
$env:CI = 'true'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$binaries = "$runtimeRoot\sqlite"
New-Item -ItemType Directory -Path $binaries -Force | Out-Null
$sqliteFiles = @(
  @{ Source = 'build/native_assets/windows/sqlite3.dll'; Name = 'sqlite3.x64.windows.dll'; Hash = '35a668f1ba0700d3ae2647f09e375bd0335a9fb43decea5fbeb742bc2657abe7' },
  @{ Source = 'build/native_assets/android/jniLibs/lib/arm64-v8a/libsqlite3.so'; Name = 'libsqlite3.arm64.android.so'; Hash = '3f1d176445e31d3324e20db5bd7a9ca766797bee5eb226bbeb5b017d8762bad8' }
)
foreach ($item in $sqliteFiles) {
  $source = Join-Path $projectRoot $item.Source
  if ((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $item.Hash) {
    throw "Cached SQLite binary does not match package sqlite3 3.3.2: $source"
  }
  Copy-Item -LiteralPath $source -Destination (Join-Path $binaries $item.Name) -Force
}
$pubspecPath = Join-Path $projectRoot 'pubspec.yaml'
$localPath = Join-Path $projectRoot 'android/local.properties'
$pubspecBytes = [IO.File]::ReadAllBytes($pubspecPath)
$localBytes = [IO.File]::ReadAllBytes($localPath)
# Recovery copies are retained outside the source tree if the host disconnects.
[IO.File]::WriteAllBytes("$runtimeRoot\pubspec.original.yaml", $pubspecBytes)
[IO.File]::WriteAllBytes("$runtimeRoot\local.original.properties", $localBytes)
try {
  $yaml = [Text.Encoding]::UTF8.GetString($pubspecBytes)
  if ($yaml -match '(?m)^hooks:') { throw 'Existing hooks configuration requires review.' }
  $binaryPath = 'file:///' + $binaries.Replace('\','/') + '/'
  [IO.File]::WriteAllText($pubspecPath, $yaml + "`nhooks:`n  user_defines:`n    sqlite3:`n      source: test-sqlite3`n      directory: '$binaryPath'`n", [Text.UTF8Encoding]::new($false))
  if ($Mode -eq 'Tests') {
    $testLog = 'tests-focused.log'
    if ($TestFiles.Count -eq 0) {
      $testLog = 'tests.log'
      $TestFiles = @('test/data/budget_total_inclusion_test.dart', 'test/data/database_migration_test.dart', 'test/data/budget_dao_test.dart', 'test/data/backup_dao_test.dart', 'test/data/local_sync_store_contract_test.dart', 'test/features/entry_budget_preview_test.dart', 'test/ui/budget_total_inclusion_test.dart', 'test/ui/desktop_budget_overview_test.dart')
    }
    & "$sdkRoot\bin\cache\dart-sdk\bin\dart.exe" "$sdkRoot\bin\cache\flutter_tools.snapshot" --suppress-analytics --no-version-check --ci test --no-pub @TestFiles --reporter expanded 2>&1 | Tee-Object "$PSScriptRoot\$testLog"
  } else {
    $local = [Text.Encoding]::UTF8.GetString($localBytes)
    $sdkProperty = $sdkRoot.Replace('\','/')
    $local = [regex]::Replace($local, '(?m)^flutter.sdk=.*$', "flutter.sdk=$sdkProperty")
    [IO.File]::WriteAllText($localPath, $local, [Text.UTF8Encoding]::new($false))
    Push-Location (Join-Path $projectRoot 'android')
    try {
      & 'C:\Users\di020\.gradle\wrapper\dists\gradle-8.14-all\c2qonpi39x1mddn7hk5gh9iqj\gradle-8.14\bin\gradle.bat' --offline --no-daemon --console=plain --init-script "$PSScriptRoot\writable-native-cache.gradle" assembleReminderTest '-Ptarget-platform=android-arm64' '-Ptarget=.scratch/budget-total-inclusion/mobile_smoke.dart' '-Ptrack-widget-creation=false' 2>&1 | Tee-Object "$PSScriptRoot\android-build.log"
    } finally { Pop-Location }
  }
  $validationExitCode = $LASTEXITCODE
} finally {
  [IO.File]::WriteAllBytes($pubspecPath, $pubspecBytes)
  [IO.File]::WriteAllBytes($localPath, $localBytes)
}
exit $validationExitCode
