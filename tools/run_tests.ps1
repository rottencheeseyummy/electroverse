# Runs all automated tests in parallel processes.
#   powershell -ExecutionPolicy Bypass -File tools/run_tests.ps1 -Godot C:\path\Godot_v4.8-stable_win64_console.exe
#   ... -Only gameplay       runs only the parts whose name contains "gameplay"
#   ... -Pack build/test/electroverse_tests.pck   tests an exported pack instead of the project folder
param([string]$Godot = "godot", [string]$Only = "", [string]$Pack = "", [int]$Jobs = 8)
$root = Split-Path $PSScriptRoot -Parent
$out = Join-Path ([IO.Path]::GetTempPath()) "electroverse_tests"
New-Item -ItemType Directory -Force $out | Out-Null
$parts = @()
foreach ($s in "solver", "components", "compiler", "mcu", "network", "industrial", "integration", "tools") { $parts += , @($s, $s, "") }
foreach ($t in "library", "level_1", "level_2", "level_3", "level_4", "level_5", "level_6") { $parts += , @("missions $t", "missions", $t) }
foreach ($t in "walking", "scenario_a", "scenario_b", "scenario_c", "scenario_d", "scenario_e", "every_control", "every_screen", "new_world") { $parts += , @("gameplay $t", "gameplay", $t) }
$queue = [Collections.Queue]::new()
foreach ($p in $parts) { if ($Only -eq "" -or $p[0].Contains($Only)) { $queue.Enqueue($p) } }
if ($Pack -ne "") { $source = "--main-pack `"$((Resolve-Path $Pack).Path)`""; $dir = $out } else { $source = "--path `"$root`""; $dir = $root }
$running = @(); $failed = 0; $checks = 0; $watch = [Diagnostics.Stopwatch]::StartNew()
while ($queue.Count -gt 0 -or $running.Count -gt 0) {
    while ($queue.Count -gt 0 -and $running.Count -lt $Jobs) {
        $p = $queue.Dequeue(); $log = Join-Path $out ($p[0].Replace(" ", "_") + ".txt")
        $a = "--headless"; if ($p[1] -eq "gameplay") { $a += " --fixed-fps 60" }
        $a += " $source res://tests/test_runner.tscn -- --suite=$($p[1])"; if ($p[2] -ne "") { $a += " --test=$($p[2])" }
        $proc = Start-Process -FilePath $Godot -ArgumentList $a -WorkingDirectory $dir -RedirectStandardOutput $log -RedirectStandardError "$log.err" -WindowStyle Hidden -PassThru
        $null = $proc.Handle          # keeps the exit code available
        $running += @{ name = $p[0]; proc = $proc; log = $log; start = Get-Date }
    }
    Start-Sleep -Milliseconds 100
    $still = @()
    foreach ($r in $running) {
        if (-not $r.proc.HasExited) {
            if (((Get-Date) - $r.start).TotalSeconds -gt 180) { $r.proc.Kill(); $r.timeout = $true } else { $still += $r; continue }
        }
        $r.proc.WaitForExit()
        $line = (Select-String -Path $r.log -Pattern "^RESULT" | Select-Object -Last 1).Line
        if ($line -match "RESULT PASS: (\d+)" -and $r.proc.ExitCode -eq 0) { $checks += [int]$Matches[1]; Write-Host ("  ok    {0,-24} {1}" -f $r.name, $line) }
        else {
            $failed++; Write-Host ("  FAIL  {0,-24} {1}" -f $r.name, $(if ($r.timeout) { "timeout" } elseif ($line) { $line } else { "no result, see $($r.log)" })) -ForegroundColor Red
            Select-String -Path $r.log, "$($r.log).err" -Pattern "FAIL|SCRIPT ERROR|Parse Error" | Select-Object -First 12 | ForEach-Object { Write-Host "          $($_.Line)" }
        }
    }
    $running = $still
}
Write-Host ("{0} parts, {1} checks, {2} parts failed, {3:n0} s" -f ($parts | Where-Object { $Only -eq "" -or $_[0].Contains($Only) }).Count, $checks, $failed, $watch.Elapsed.TotalSeconds)
exit $(if ($failed -gt 0) { 1 } else { 0 })
