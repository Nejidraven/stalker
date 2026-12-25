# Все проверки одним вызовом, в выводе только итоги и ошибки.
# powershell -NoProfile -ExecutionPolicy Bypass -File tools\check.ps1 [-Import]
param([switch]$Import)
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}
$godot = "D:\godot\Godot_v4.7.2-stable_win64.exe"
$root = Split-Path $PSScriptRoot -Parent
$shots = Join-Path $root "_shots\check"
$bad = 'SCRIPT ERROR|Parse Error|^ERROR|FAIL'
$skip = 'material|ObjectDB|Parameter "t" is null'
$failed = 0

function Run($name, $a, [switch]$test) {
    $out = & $godot --path $root @a 2>&1 | ForEach-Object { "$_" }
    $errs = @($out | Where-Object { $_ -cmatch $bad -and $_ -notmatch $skip } | Select-Object -Unique -First 8)
    if ($test -and -not ($out -match 'SCRIPT итог: ошибок\s+0\b')) { $errs += "нет итога без ошибок" }
    if ($errs.Count) { $script:failed++; "${name}: ОШИБКИ"; $errs | ForEach-Object { "  $_" } }
    else { "${name}: ок" }
}

if ($Import) { Run "import" @("--headless", "--import") }
Run "запуск" @("--headless", "--quit-after", "300")
foreach ($t in "map_t", "ai_t", "trade_t") {
    $d = Join-Path $shots $t
    New-Item -ItemType Directory -Force $d | Out-Null
    Run $t @("--quit-after", "30000", "--script", "res://scripts/debug/$t.gd", "--", $d) -test
}
"итого с ошибками: $failed (скриншоты: _shots\check)"
exit $failed
