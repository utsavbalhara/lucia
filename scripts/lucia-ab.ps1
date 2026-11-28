# lucia's laptop test: the same scene with untouched foxhound 0.2.0-pre.5 and with lucia's groups of changes,
# one run each, every run started the same way, and one table at the end.
#
#   .\lucia-ab.ps1 -GameExe 'D:\GTA VI\game_scarlett_master.exe' -Lucia 'C:\lucia' -Foxhound 'C:\foxhound-pre5'
#   .\lucia-ab.ps1 ... -Runs memory,cpu            only these runs
#   .\lucia-ab.ps1 ... -Bisect gpu                 a group that crashed or ran slower, half of it at a time
#   .\lucia-ab.ps1 -SelfTest                       checks the summary code on made-up data (CI runs it)
#
# -Lucia and -Foxhound are folders holding each build's victory.exe (the two downloads of lucia's CI).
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
# Run 2 (lucia, VICTORY_LUCIA=off) is pre.5's code plus lucia's always-on fixes (LUCIA.md, "Fixes
# without a switch"): a gap between runs 1 and 2 points at those fixes.
#
# foxhound's own switches that are off by default get runs of their own on untouched foxhound, never in
# lucia's groups: fh-unlocked (VICTORY_FAULT_UNLOCKED=1, write faults without the guards' lock) and
# fh-framegen (VICTORY_FRAMEGEN=1, DLSS Frame Generation: it needs DLSS and the Streamline folder set in
# the launcher). Both are taken out of your launcher's switches for every other run, so those stay
# comparable. With frame generation the frames shown are about twice the frames made: compare its
# preparing and gpu_wait columns, not only fps.

param(
    [string]$GameExe,
    [string]$Lucia,
    [Alias('Pre4')]
    [string]$Foxhound,
    [string]$LauncherLog,
    [int]$Seconds = 180,
    [string[]]$Runs = @('foxhound', 'off', 'defaults', 'memory', 'cpu', 'gpu', 'fixes', 'shaders', 'all', 'fh-unlocked', 'fh-framegen'),
    [string]$Bisect,
    [string]$Out = (Join-Path $env:USERPROFILE 'lucia-ab'),
    [switch]$NoWarmUp,
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'

# The shader switches: never in a group (they change translations), so their own run.
$ShaderSwitches = [ordered]@{ VICTORY_THREAD_TICKET = '1'; VICTORY_SHADER_FIXES = '1' }

# foxhound's own off-by-default switches, each tried on untouched foxhound (never in a lucia group).
$FoxhoundSwitches = [ordered]@{ 'fh-unlocked' = @{ VICTORY_FAULT_UNLOCKED = '1' }; 'fh-framegen' = @{ VICTORY_FRAMEGEN = '1' } }

# What each run adds to the launcher's switches.
function RunSwitches([string]$run) {
    switch ($run) {
        'foxhound' { return @{} }
        'fh-unlocked' { return $FoxhoundSwitches['fh-unlocked'].Clone() }
        'fh-framegen' { return $FoxhoundSwitches['fh-framegen'].Clone() }
        'off' { return @{ VICTORY_LUCIA = 'off' } }
        'defaults' { return @{} }
        'memory' { return @{ VICTORY_LUCIA = 'memory' } }
        'cpu' { return @{ VICTORY_LUCIA = 'cpu' } }
        'gpu' { return @{ VICTORY_LUCIA = 'gpu' } }
        'fixes' { return @{ VICTORY_LUCIA = 'fixes' } }
        'shaders' { $s = @{}; foreach ($k in $ShaderSwitches.Keys) { $s[$k] = $ShaderSwitches[$k] }; return $s }
        'all' { $s = @{ VICTORY_LUCIA = 'memory,cpu,gpu,fixes' }; foreach ($k in $ShaderSwitches.Keys) { $s[$k] = $ShaderSwitches[$k] }; return $s }
        default { throw "unknown run '$run' (foxhound, off, defaults, memory, cpu, gpu, fixes, shaders, all, fh-unlocked, fh-framegen)" }
    }
}

# The launcher's switches from its log's first line:
# "# launcher ...; switches: VICTORY_A=1 VICTORY_B=2 ..." (VICTORY_GAME_DIR is left out there).
function LauncherSwitches([string]$line) {
    $sw = @{}
    $at = $line.IndexOf('switches: ')
    if ($at -lt 0) { throw "not a launcher log line: $line" }
    # Each value runs to the next " VICTORY_X=" or the end: values may hold spaces
    # (VICTORY_CONTROLS_FILE under a profile such as C:\Users\Some Name).
    foreach ($m in [regex]::Matches($line.Substring($at + 10).Trim(), '(VICTORY_[A-Z0-9_]+)=(.*?)(?= VICTORY_[A-Z0-9_]+=|$)')) {
        $sw[$m.Groups[1].Value] = $m.Groups[2].Value
    }
    # A previous lucia test's own switches are not the launcher's; and F1/F2 are the
    # game's own here (VICTORY_LAUNCHER_KEYS hands them to a launcher that reads the
    # game's output, which this script does not).
    foreach ($k in @('VICTORY_LUCIA', 'VICTORY_FRAME_TIMINGS_FILE', 'VICTORY_LAUNCHER_KEYS', 'VICTORY_FAULT_UNLOCKED', 'VICTORY_FRAMEGEN') + @($ShaderSwitches.Keys)) { $sw.Remove($k) }
    return $sw
}

# The game's own frame-rate lines, one a second in every build, untouched foxhound's too:
# "29.1 fps, 34.4 ms/frame (21.0 preparing: ...; 9.8 on the GPU; ...". Of the last
# $seconds of them: the mean fps, the worst second, and the ms a frame spent
# preparing submissions and waiting for the GPU (both builds measured the same way).
function LogSummary([string]$log, [int]$seconds) {
    if (-not (Test-Path $log)) { return $null }
    $rx = '(\d+(?:\.\d+)?) fps, (\d+(?:\.\d+)?) ms/frame \((\d+(?:\.\d+)?) preparing:.*?; (\d+(?:\.\d+)?) on the\s+GPU'
    $seen = @(Select-String -Path $log -Pattern $rx | ForEach-Object { $_.Matches[0] })
    if ($seen.Count -eq 0) { return $null }
    $last = @($seen | Select-Object -Last ([Math]::Max(1, $seconds)))
    $fps = @($last | ForEach-Object { [double]$_.Groups[1].Value })
    $prep = @($last | ForEach-Object { [double]$_.Groups[3].Value })
    $gpu = @($last | ForEach-Object { [double]$_.Groups[4].Value })
    return [pscustomobject]@{
        seconds = $last.Count
        fps = [Math]::Round(($fps | Measure-Object -Average).Average, 2)
        worst_second_fps = [Math]::Round(($fps | Measure-Object -Minimum).Minimum, 1)
        preparing_ms = [Math]::Round(($prep | Measure-Object -Average).Average, 1)
        gpu_wait_ms = [Math]::Round(($gpu | Measure-Object -Average).Average, 1)
    }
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
        $env1 = LauncherSwitches '# launcher 1.0; card: NVIDIA GeForce RTX 4050 Laptop GPU 6 GB; console=series-s; display=fullscreen; switches: VICTORY_AMBIENT=0.8 VICTORY_CONTROLS_FILE=C:\Users\Some Name\AppData\Local\foxhound\controls.json VICTORY_LAUNCHER_KEYS=1 VICTORY_LUCIA=memory VICTORY_THIN=1 VICTORY_VRAM_BUDGET_MB=6144'
        if ($env1.VICTORY_THIN -ne '1' -or $env1.VICTORY_VRAM_BUDGET_MB -ne '6144' -or $env1.ContainsKey('VICTORY_LUCIA')) { throw 'launcher switches' }
        if ($env1.VICTORY_CONTROLS_FILE -ne 'C:\Users\Some Name\AppData\Local\foxhound\controls.json') { throw "a path with a space: '$($env1.VICTORY_CONTROLS_FILE)'" }
        if ($env1.ContainsKey('VICTORY_LAUNCHER_KEYS')) { throw 'launcher keys kept' }
        $game = Join-Path $dir 'game.log'
        $glines = @()
        foreach ($f in @(30.0, 28.5, 12.0, 29.5)) {
            $glines += "2026-11-28T10:00:00.000Z  INFO victory_gpu::host: $f fps, $([Math]::Round(1000 / $f, 1)) ms/frame (21.0 preparing: copies 1.0 ms 2.0 MB, textures 0.5 ms 1.0 MB; 9.5 on the GPU; 0.4 copying back 0.1 MB), 4000 draws/frame"
        }
        Set-Content -Path $game -Value $glines -Encoding ascii
        $ls = LogSummary $game 3
        if ($ls.seconds -ne 3 -or $ls.fps -ne 23.33 -or $ls.worst_second_fps -ne 12 -or $ls.preparing_ms -ne 21 -or $ls.gpu_wait_ms -ne 9.5) { throw "log summary $($ls | Out-String)" }
        if ($null -ne (LogSummary (Join-Path $dir 'none.log') 3)) { throw 'a missing log summarised' }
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
        foreach ($r in @('foxhound', 'off', 'defaults', 'memory', 'cpu', 'gpu', 'fixes', 'shaders', 'all', 'fh-unlocked', 'fh-framegen')) { $null = RunSwitches $r }
        'lucia-ab self-test: ok'
    } finally { Remove-Item -Recurse -Force $dir }
    return
}

if (-not $GameExe -or -not $Lucia) { throw 'give -GameExe and -Lucia (and -Foxhound for run 1 and the fh- runs)' }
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
    $ls = LogSummary $log $Seconds
    $trouble = Trouble $log
    if ($crashed -and -not $trouble) { $trouble = "the game ended by itself (exit $($s.process.ExitCode))" }
    $row = [pscustomobject]@{
        run = $name; build = $build
        # From the game's own frame-rate line (foxhound and lucia alike).
        log_fps = $ls.fps; worst_second = $ls.worst_second_fps; preparing_ms = $ls.preparing_ms; gpu_wait_ms = $ls.gpu_wait_ms
        # From the frame CSV (lucia's builds only).
        fps = $sum.fps; low1_fps = $sum.low1_fps; median_ms = $sum.median_ms; longest_ms = $sum.longest_ms
        vram_peak_mb = $sum.vram_peak_mb; vram_budget_mb = $sum.vram_budget_mb; frames = $sum.frames
        trouble = $trouble; log = $log
    }
    $results.Add($row)
    "   log: $($row.log_fps) fps (worst second $($row.worst_second)), preparing $($row.preparing_ms) ms, waiting for the GPU $($row.gpu_wait_ms) ms; CSV: fps $($row.fps), 1% low $($row.low1_fps), longest $($row.longest_ms) ms, VRAM $($row.vram_peak_mb)/$($row.vram_budget_mb) MB $(if ($trouble) { "; TROUBLE: $trouble" })"
}

function WarmUp([string]$build, [string]$exeDir) {
    if ($NoWarmUp -or $warmed[$build]) { return }
    $warmed[$build] = $true
    One "warmup-$build" $build $exeDir @{} $false
}

if ($Bisect) {
    if ($Bisect -eq 'all') { throw "'all' is every group at once: run the groups one at a time (-Runs memory,cpu,gpu,fixes,shaders), then bisect the one that fails" }
    # The group's switches, from the newest log of its run (the shader switches: their
    # own list), then each half on its own (set by themselves: VICTORY_LUCIA unset).
    if ($Bisect -eq 'shaders') {
        $all = [ordered]@{}
        foreach ($k in $ShaderSwitches.Keys) { $all[$k] = $ShaderSwitches[$k] }
    } else {
        $groupLog = Get-ChildItem $Out -Filter "$Bisect-*.log" | Sort-Object Name | Select-Object -Last 1 -ExpandProperty FullName
        if (-not $groupLog) { throw "no log of a '$Bisect' run in ${Out}: run it first" }
        $all = GroupSwitches $groupLog $Bisect
    }
    if ($all.Count -lt 2) { throw "the '$Bisect' run's log names $($all.Count) switch(es), nothing to split" }
    $names = @($all.Keys)
    $half = [int][Math]::Ceiling($names.Count / 2)
    $build = if ($Bisect -eq 'shaders') { 'lucia-shaders' } else { 'lucia' }
    WarmUp $build $Lucia
    foreach ($part in @(@($names[0..($half - 1)]), @($names[$half..($names.Count - 1)]))) {
        $adds = @{}
        foreach ($n in $part) { $adds[$n] = $all[$n] }
        One ("$Bisect-half-" + ($part -join '+').Replace('VICTORY_', '')) $build $Lucia $adds $true
    }
} else {
    foreach ($run in $Runs) {
        $adds = RunSwitches $run
        if ($run -eq 'foxhound' -or $run -like 'fh-*') {
            if (-not $Foxhound) { "skipping ${run}: no -Foxhound folder"; continue }
            WarmUp 'foxhound' $Foxhound
            One $run 'foxhound' $Foxhound $adds $true
        } else {
            $build = if ($run -in @('shaders', 'all')) { 'lucia-shaders' } else { 'lucia' }
            WarmUp $build $Lucia
            One $run $build $Lucia $adds $true
        }
    }
}

''
$results | Format-Table run, build, log_fps, worst_second, preparing_ms, gpu_wait_ms, fps, low1_fps, longest_ms, vram_peak_mb, vram_budget_mb, trouble -AutoSize
'log_fps .. gpu_wait_ms: the game''s own frame-rate line, the same in both builds. fps .. vram: lucia''s frame CSV (none for foxhound''s runs).'
'preparing well above gpu_wait: the CPU is the limit; the other way round: the card is.'
$summary = Join-Path $Out ('summary-{0:yyyyMMdd-HHmmss}.csv' -f (Get-Date))
$results | Export-Csv -NoTypeInformation $summary
"table saved: $summary"
"Run 2 (off) is pre.5 plus lucia's always-on fixes; a gap between foxhound and off points at those."
