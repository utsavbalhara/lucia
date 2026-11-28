# lucia's laptop test: the same scene with foxhound 0.2.0-pre.4 and with lucia's groups of changes,
# one run each, every run started the same way, and one table at the end.
#
#   .\lucia-ab.ps1 -GameExe 'D:\GTA VI\game_scarlett_master.exe' -Lucia 'C:\lucia' -Pre4 'C:\foxhound-pre4'
#   .\lucia-ab.ps1 ... -Runs memory,cpu            only these runs
#   .\lucia-ab.ps1 ... -Bisect gpu                 a group that crashed or ran slower, half of it at a time
#   .\lucia-ab.ps1 -SelfTest                       checks the summary code on made-up data (CI runs it)
#
# -Lucia and -Pre4 are folders holding each build's victory.exe (the two downloads of lucia's CI).
#
# Every run:
# - takes your launcher's own switches (the newest foxhound-*.log under %LOCALAPPDATA%\foxhound\logs,
#   or -LauncherLog), so it runs as your launcher does: Series S, your VRAM limit, display, controls;
# - adds only what the run tests (VICTORY_LUCIA=<groups>, or the shader switches);
# - writes every frame to a CSV (VICTORY_FRAME_TIMINGS_FILE) and the game's log beside it.
# Each build has its own cache folder, its shaders translated and pipelines made once, and one warm-up
# run that is not counted (a first run compiles pipelines and stutters).
#
# What you do: when a run starts, load the same save and go to the same place; press Enter there.
# The script then counts -Seconds (stand still for the first third, then walk your usual route) and
# ends the game. Keep the charger in, the same power mode, and let the laptop cool between runs.
# Run twice when two results are within about 5 % of each other.
#
# Run 2 (lucia, VICTORY_LUCIA=off) is pre.4's code plus lucia's always-on fixes (LUCIA.md, "Fixes
# without a switch"): a gap between runs 1 and 2 points at those fixes.

param(
    [string]$GameExe,
    [string]$Lucia,
    [string]$Pre4,
    [string]$LauncherLog,
    [int]$Seconds = 180,
    [string[]]$Runs = @('pre4', 'off', 'defaults', 'memory', 'cpu', 'gpu', 'shaders', 'all'),
    [string]$Bisect,
    [string]$Out = (Join-Path $env:USERPROFILE 'lucia-ab'),
    [switch]$NoWarmUp,
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'

# The shader switches: never in a group (they change translations), so their own run.
$ShaderSwitches = [ordered]@{ VICTORY_THREAD_TICKET = '1'; VICTORY_UNDERWATER_WAVE32 = '1'; VICTORY_SHADER_FIXES = '1' }

# What each run adds to the launcher's switches.
function RunSwitches([string]$run) {
    switch ($run) {
        'pre4' { return @{} }
        'off' { return @{ VICTORY_LUCIA = 'off' } }
        'defaults' { return @{} }
        'memory' { return @{ VICTORY_LUCIA = 'memory' } }
        'cpu' { return @{ VICTORY_LUCIA = 'cpu' } }
        'gpu' { return @{ VICTORY_LUCIA = 'gpu' } }
        'fixes' { return @{ VICTORY_LUCIA = 'fixes' } }
        'shaders' { $s = @{}; foreach ($k in $ShaderSwitches.Keys) { $s[$k] = $ShaderSwitches[$k] }; return $s }
        'all' { $s = @{ VICTORY_LUCIA = 'memory,cpu,gpu,fixes' }; foreach ($k in $ShaderSwitches.Keys) { $s[$k] = $ShaderSwitches[$k] }; return $s }
        default { throw "unknown run '$run' (pre4, off, defaults, memory, cpu, gpu, fixes, shaders, all)" }
    }
}

# The launcher's switches from its log's first line:
# "# launcher ...; switches: VICTORY_A=1 VICTORY_B=2 ..." (VICTORY_GAME_DIR is left out there).
function LauncherSwitches([string]$line) {
    $sw = @{}
    $at = $line.IndexOf('switches: ')
    if ($at -lt 0) { throw "not a launcher log line: $line" }
    foreach ($part in ($line.Substring($at + 10).Trim() -split ' ')) {
        $eq = $part.IndexOf('=')
        if ($eq -gt 0) { $sw[$part.Substring(0, $eq)] = $part.Substring($eq + 1) }
    }
    # A previous lucia test's own switches are not the launcher's.
    foreach ($k in @('VICTORY_LUCIA', 'VICTORY_FRAME_TIMINGS_FILE') + @($ShaderSwitches.Keys)) { $sw.Remove($k) }
    return $sw
}

# The summary of one run's CSV (frame,interval_us,queued_pipelines,vram_budget_mb,vram_used_mb):
# its last $seconds, or all of it when shorter.
function Summarize([string]$csv, [int]$seconds) {
    $rows = @(Import-Csv $csv)
    if ($rows.Count -eq 0) { return $null }
    $ms = New-Object System.Collections.Generic.List[double]
    $budget = 0; $used = 0; $total = 0.0
    for ($i = $rows.Count - 1; $i -ge 0; $i--) {
        $t = [double]$rows[$i].interval_us / 1000.0
        if ($total + $t -gt $seconds * 1000.0 -and $ms.Count -gt 0) { break }
        $total += $t
        $ms.Add($t)
        $b = [int]$rows[$i].vram_budget_mb; $u = [int]$rows[$i].vram_used_mb
        if ($b -gt $budget) { $budget = $b }
        if ($u -gt $used) { $used = $u }
    }
    $sorted = @($ms | Sort-Object)
    $at = { param($q) $sorted[[int][Math]::Round(($sorted.Count - 1) * $q)] }
    $p99 = & $at 0.99
    return [pscustomobject]@{
        frames = $sorted.Count
        seconds = [Math]::Round($total / 1000.0, 1)
        fps = [Math]::Round($sorted.Count / ($total / 1000.0), 2)
        median_ms = [Math]::Round((& $at 0.5), 1)
        low1_fps = [Math]::Round(1000.0 / $p99, 2)
        longest_ms = [Math]::Round($sorted[$sorted.Count - 1], 1)
        vram_peak_mb = $used
        vram_budget_mb = $budget
    }
}

# What went wrong in a run, from the game's log ('' when nothing).
function Trouble([string]$log) {
    if (-not (Test-Path $log)) { return 'no log' }
    $hit = Select-String -Path $log -Pattern 'DEVICE_REMOVED|device (was )?removed|lost the device|panicked at|0x887A0005|0x887A0006' -List
    if ($hit) { return $hit.Line.Trim() }
    return ''
}

# The lucia switches a group turned on, from a run's log ("lucia: VICTORY_X=v (group memory): ...").
function GroupSwitches([string]$log, [string]$group) {
    $found = [ordered]@{}
    foreach ($m in (Select-String -Path $log -Pattern "lucia: (VICTORY_[A-Z0-9_]+)=(\S+) \(group $group\)")) {
        $found[$m.Matches[0].Groups[1].Value] = $m.Matches[0].Groups[2].Value
    }
    return $found
}

if ($SelfTest) {
    $dir = Join-Path ([IO.Path]::GetTempPath()) ('lucia-ab-test-' + [guid]::NewGuid())
    New-Item -ItemType Directory $dir | Out-Null
    try {
        # 300 frames of 40 ms, every tenth 100 ms, VRAM rising to 5,100 of 5,600 MB.
        $csv = Join-Path $dir 'run.csv'
        $lines = @('frame,interval_us,queued_pipelines,vram_budget_mb,vram_used_mb')
        for ($f = 1; $f -le 300; $f++) {
            $us = if ($f % 10 -eq 0) { 100000 } else { 40000 }
            $lines += "$f,$us,0,5600,$(4000 + [Math]::Min($f, 1100))"
        }
        Set-Content -Path $csv -Value $lines -Encoding ascii
        $s = Summarize $csv 10000
        if ($s.frames -ne 300) { throw "frames $($s.frames)" }
        if ([Math]::Abs($s.fps - (300 / 13.8)) -gt 0.01) { throw "fps $($s.fps)" }
        if ($s.median_ms -ne 40) { throw "median $($s.median_ms)" }
        if ($s.low1_fps -ne 10) { throw "1% low $($s.low1_fps)" }
        if ($s.longest_ms -ne 100) { throw "longest $($s.longest_ms)" }
        if ($s.vram_peak_mb -ne 4300 -or $s.vram_budget_mb -ne 5600) { throw "vram $($s.vram_peak_mb)/$($s.vram_budget_mb)" }
        # Only the last 2 seconds: 46 frames (5 of 100 ms, 45 of 40 ms would be 2.3 s).
        $last = Summarize $csv 2
        if ($last.frames -lt 40 -or $last.frames -gt 50 -or $last.seconds -gt 2.0) { throw "window $($last.frames) frames, $($last.seconds) s" }
        $env1 = LauncherSwitches '# launcher 1.0; card: NVIDIA GeForce RTX 4050 Laptop GPU 6 GB; console=series-s; display=fullscreen; switches: VICTORY_AMBIENT=0.8 VICTORY_LUCIA=memory VICTORY_THIN=1 VICTORY_VRAM_BUDGET_MB=6144'
        if ($env1.VICTORY_THIN -ne '1' -or $env1.VICTORY_VRAM_BUDGET_MB -ne '6144' -or $env1.ContainsKey('VICTORY_LUCIA')) { throw 'launcher switches' }
        $log = Join-Path $dir 'run.log'
        Set-Content -Path $log -Encoding ascii -Value @(
            'lucia: VICTORY_LUCIA groups [gpu]',
            'lucia: VICTORY_GPU_A=1 (group gpu): one',
            'lucia: VICTORY_GPU_B=30 (group gpu): two',
            'lucia: VICTORY_PANEL_X=1 (default): three')
        $g = GroupSwitches $log 'gpu'
        if ($g.Count -ne 2 -or $g['VICTORY_GPU_B'] -ne '30') { throw "group switches $($g.Keys -join ',')" }
        if ((Trouble $log) -ne '') { throw 'trouble in a clean log' }
        Add-Content -Path $log -Value 'ERROR the device was removed (DXGI_ERROR_DEVICE_REMOVED)'
        if ((Trouble $log) -eq '') { throw 'a removed device not seen' }
        foreach ($r in @('pre4', 'off', 'defaults', 'memory', 'cpu', 'gpu', 'fixes', 'shaders', 'all')) { $null = RunSwitches $r }
        'lucia-ab self-test: ok'
    } finally { Remove-Item -Recurse -Force $dir }
    return
}

if (-not $GameExe -or -not $Lucia) { throw 'give -GameExe and -Lucia (and -Pre4 for run 1)' }
if (-not (Test-Path $GameExe)) { throw "no $GameExe" }
New-Item -ItemType Directory -Force $Out | Out-Null

if (-not $LauncherLog) {
    $logs = Join-Path $env:LOCALAPPDATA 'foxhound\logs'
    $LauncherLog = Get-ChildItem $logs -Filter 'foxhound-*.log' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1 -ExpandProperty FullName
    if (-not $LauncherLog) { throw "no launcher log in ${logs}: start the game once from your launcher first" }
}
$base = LauncherSwitches (Get-Content $LauncherLog -TotalCount 1)
$base['VICTORY_GAME_DIR'] = Split-Path -Parent $GameExe
$base['VICTORY_LOG'] = 'info'
"launcher switches from $LauncherLog ($($base.Count))"

# victory.exe through cmd.exe, both its outputs to $log; only $switches' VICTORY_* reach it.
function Start-Victory([string]$exeDir, [hashtable]$switches, [string]$arguments, [string]$log) {
    $victory = Join-Path $exeDir 'victory.exe'
    $i = New-Object System.Diagnostics.ProcessStartInfo $env:ComSpec, "/d /c `"`"$victory`" $arguments > `"$log`" 2>&1`""
    $i.UseShellExecute = $false
    $i.WorkingDirectory = $exeDir
    foreach ($k in @($i.EnvironmentVariables.Keys)) { if ($k -like 'VICTORY_*') { $i.EnvironmentVariables.Remove($k) } }
    foreach ($k in $switches.Keys) { $i.EnvironmentVariables[$k] = $switches[$k] }
    return @{ process = [System.Diagnostics.Process]::Start($i) }
}

function Stop-Victory($started) {
    if (-not $started.process.HasExited) {
        # The game is cmd.exe's child: the whole tree goes.
        & taskkill.exe /T /F /PID $started.process.Id 2>&1 | Out-Null
        $started.process.WaitForExit(15000) | Out-Null
    }
    Start-Sleep -Milliseconds 500
}

# Shaders and pipelines, once per build and per set of shader switches.
function Prepare([string]$build, [string]$exeDir, [hashtable]$switches) {
    $shaders = ($ShaderSwitches.Keys | Where-Object { $switches.ContainsKey($_) } | ForEach-Object { "$_=$($switches[$_])" }) -join ' '
    $exe = Get-Item (Join-Path $exeDir 'victory.exe')
    $stamp = "$($exe.Length) $($exe.LastWriteTimeUtc.Ticks) $shaders"
    $stampFile = Join-Path $Out "prepared-$build.txt"
    if ((Get-Content $stampFile -Raw -ErrorAction SilentlyContinue) -eq $stamp) { return }
    $env2 = $switches.Clone(); $env2['VICTORY_HOST_WAVE'] = '32'
    "$build`: translating the title's shaders (minutes; up to 15 the first time)"
    $s = Start-Victory $exeDir $env2 "shaders `"$(Split-Path -Parent $GameExe)`"" (Join-Path $Out "prepare-$build.log")
    $s.process.WaitForExit()
    if ($s.process.ExitCode -ne 0) { throw "$build`: shaders failed (see prepare-$build.log)" }
    $s = Start-Victory $exeDir $env2 'warm' (Join-Path $Out "warm-$build.log")
    $s.process.WaitForExit()
    [IO.File]::WriteAllText($stampFile, $stamp)
}

$results = New-Object System.Collections.Generic.List[object]
$warmed = @{}

function One([string]$name, [string]$build, [string]$exeDir, [hashtable]$adds, [bool]$counted) {
    $switches = $base.Clone()
    foreach ($k in $adds.Keys) { $switches[$k] = $adds[$k] }
    $switches['VICTORY_CACHE_DIR'] = Join-Path $Out "cache-$build"
    Prepare $build $exeDir $switches
    $stamp = Get-Date -Format 'HHmmss'
    $csv = Join-Path $Out "$name-$stamp.csv"; $log = Join-Path $Out "$name-$stamp.log"
    $switches['VICTORY_FRAME_TIMINGS_FILE'] = $csv
    ''
    "== $name ($build) $(($adds.Keys | Sort-Object | ForEach-Object { "$_=$($adds[$_])" }) -join ' ')"
    $s = Start-Victory $exeDir $switches "run `"$GameExe`" --console series-s --execute" $log
    Read-Host '   load your save, go to the start point, then press Enter'
    $began = Get-Date
    while (((Get-Date) - $began).TotalSeconds -lt $Seconds -and -not $s.process.HasExited) { Start-Sleep -Seconds 1 }
    $crashed = $s.process.HasExited
    Stop-Victory $s
    if (-not $counted) { "   warm-up done (not counted)"; return }
    $sum = if (Test-Path $csv) { Summarize $csv $Seconds } else { $null }
    $trouble = Trouble $log
    if ($crashed -and -not $trouble) { $trouble = "the game ended by itself (exit $($s.process.ExitCode))" }
    $row = [pscustomobject]@{
        run = $name; build = $build
        fps = $sum.fps; low1_fps = $sum.low1_fps; median_ms = $sum.median_ms; longest_ms = $sum.longest_ms
        vram_peak_mb = $sum.vram_peak_mb; vram_budget_mb = $sum.vram_budget_mb; frames = $sum.frames
        trouble = $trouble; log = $log
    }
    $results.Add($row)
    "   fps $($row.fps), 1% low $($row.low1_fps), longest $($row.longest_ms) ms, VRAM $($row.vram_peak_mb)/$($row.vram_budget_mb) MB $(if ($trouble) { "; TROUBLE: $trouble" })"
}

function WarmUp([string]$build, [string]$exeDir) {
    if ($NoWarmUp -or $warmed[$build]) { return }
    $warmed[$build] = $true
    One "warmup-$build" $build $exeDir @{} $false
}

if ($Bisect) {
    # The group's switches, from the newest log of its run, then each half on its own (set by
    # themselves: VICTORY_LUCIA is left unset).
    $groupLog = Get-ChildItem $Out -Filter "$Bisect-*.log" | Sort-Object Name | Select-Object -Last 1 -ExpandProperty FullName
    if (-not $groupLog) { throw "no log of a '$Bisect' run in ${Out}: run it first" }
    $all = GroupSwitches $groupLog $Bisect
    if ($all.Count -lt 2) { throw "the '$Bisect' run's log names $($all.Count) switch(es), nothing to split" }
    $names = @($all.Keys)
    $half = [int][Math]::Ceiling($names.Count / 2)
    WarmUp 'lucia' $Lucia
    foreach ($part in @(@($names[0..($half - 1)]), @($names[$half..($names.Count - 1)]))) {
        $adds = @{}
        foreach ($n in $part) { $adds[$n] = $all[$n] }
        One ("$Bisect-half-" + ($part -join '+').Replace('VICTORY_', '')) 'lucia' $Lucia $adds $true
    }
} else {
    foreach ($run in $Runs) {
        $adds = RunSwitches $run
        if ($run -eq 'pre4') {
            if (-not $Pre4) { "skipping pre4: no -Pre4 folder"; continue }
            WarmUp 'pre4' $Pre4
            One $run 'pre4' $Pre4 $adds $true
        } else {
            $build = if ($run -in @('shaders', 'all')) { 'lucia-shaders' } else { 'lucia' }
            WarmUp $build $Lucia
            One $run $build $Lucia $adds $true
        }
    }
}

''
$results | Format-Table run, build, fps, low1_fps, median_ms, longest_ms, vram_peak_mb, vram_budget_mb, trouble -AutoSize
$summary = Join-Path $Out ('summary-{0:yyyyMMdd-HHmmss}.csv' -f (Get-Date))
$results | Export-Csv -NoTypeInformation $summary
"table saved: $summary"
"Run 2 (off) is pre.4 plus lucia's always-on fixes; a gap between pre4 and off points at those."
