param([Parameter(Mandatory=$true)][ValidatePattern('^[a-z0-9-]+$')][string]$Name)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$adb = 'C:\Users\di020\AppData\Local\Android\Sdk\platform-tools\adb.exe'
$device = 'R3CR30YFJ2N'
$focus = & $adb -s $device shell dumpsys window windows | Select-String 'mCurrentFocus='
if ($focus -notmatch 'com\.my_little_budget\.remindertest/') {
  throw "Test app is not in the foreground: $focus"
}
& $adb -s $device shell uiautomator dump /data/local/tmp/budget-test.xml
& $adb -s $device pull /data/local/tmp/budget-test.xml "$PSScriptRoot/$Name.xml"
& $adb -s $device shell screencap -p /data/local/tmp/budget-test.png
& $adb -s $device pull /data/local/tmp/budget-test.png "$PSScriptRoot/$Name.png"
[xml]$hierarchy = Get-Content -LiteralPath "$PSScriptRoot/$Name.xml" -Raw -Encoding utf8
foreach ($node in $hierarchy.SelectNodes('//node')) {
  if ($node.text -or $node.'content-desc') {
    [pscustomobject]@{
      text = $node.text
      description = $node.'content-desc'
      bounds = $node.bounds
      checked = $node.checked
    } | ConvertTo-Json -Compress
  }
}
