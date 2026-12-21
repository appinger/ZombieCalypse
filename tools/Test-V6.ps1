# Real-time soak with the regular Vulkan scene. No interaction with the
# player's instance or save slots. Retain the logs even on process failure.
param([ValidateSet(6,7,8)][int]$Version = 6)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$world = $root
$engine = Join-Path $root '.tools\godot\Godot_v4.7.2-stable_win64.exe'
$testDir = Join-Path $root (".tools\v$Version-qa\" + [Guid]::NewGuid().ToString('N'))
$profile = Join-Path $testDir 'LastColony3D'
$log = Join-Path $testDir 'soak.log'
New-Item -ItemType Directory -Path $profile -Force | Out-Null
$originalData = $env:APPDATA
$originalFlag = $env:LASTCOLONY_TEST_PROFILE
try {
    $env:APPDATA = $testDir
    $env:LASTCOLONY_TEST_PROFILE = $profile.Replace('\','/')
    Write-Output "Protokoll $log"
    $params = @('--path', ('"' + $world + '"'), '--log-file', ('"' + $log + '"'),
        '--disable-vsync', '--max-fps', '45', '--position', '-6000,-4000',
        '--quit-after', '11000', '--script', 'soak_v6.gd', '--', "--v$Version")
    $process = Start-Process -FilePath $engine -WorkingDirectory $world -ArgumentList $params -WindowStyle Hidden -PassThru
    if (-not $process.WaitForExit(300000)) {
        $process.Kill()
        throw 'Der Testlauf hat nach 300 Sekunden das Zeitlimit erreicht.'
    }
    $lines = Get-Content -LiteralPath $log
    $lines | Select-String '^SOAK |^PASS |^FAIL|ERROR:'
    if ($process.ExitCode -ne 0 -or ($lines -match 'ERROR:|^FAIL') -or -not ($lines -match "^PASS V$Version")) {
        throw "Fehler im Testlauf. Exitcode $($process.ExitCode), Protokoll $log"
    }
    $session = Get-ChildItem -LiteralPath (Join-Path $profile 'diagnostics') -Filter 'camp-*.jsonl' | Select-Object -First 1
    $events = Get-Content -LiteralPath $session.FullName | ForEach-Object { ConvertFrom-Json $_ }
    if ($events[-1].event -ne 'scene_exit' -or 'loaded' -notin $events.event -or 'checkpoint_end' -notin $events.event) {
        throw 'Sicherung, Laden oder Sitzungsende fehlen im Protokoll.'
    }
} finally {
    $env:APPDATA = $originalData
    $env:LASTCOLONY_TEST_PROFILE = $originalFlag
}
