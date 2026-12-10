param(
    [Parameter(Mandatory = $true)][string]$RuntimeRoot,
    [Parameter(Mandatory = $true)][string]$OutputDirectory,
    [string[]]$Sizes = @('32', '64', '100'),
    [int]$Cores = 0,
    [int]$Steps = 60,
    [switch]$SkipConverge
)
# Benchmarks FoamWin's GPU solvers against stock OpenFOAM on the CPU (foamWin issue #13).
#
# Public cases only, generated here from scripts/check-gpu/cases and scaled by their blockMeshDict:
#   cavity     steady laminar lid-driven cavity, N^3 cells
#   duct       steady kEpsilon duct with wall functions, 5n x n x n cells (n = N/2)
#   transient  transient laminar cavity, N^3 cells, Courant number 0.5
# For each size it runs:
#   foamRun on -Cores MS-MPI ranks (GAMG), the reference;
#   gpuSimpleFoam (cavity, duct);
#   coupledSimpleFoamAmgX (cavity; time to converge only, as its outer iterations differ from SIMPLE's);
#   foamRun with `solver AmgX;` for p on 1 rank and on -Cores ranks (transient).
#
# Time per step is wall clock: each case runs for 10 steps and for 10 + -Steps steps, and the
# difference is divided by -Steps (ten or a hundred times more steps when that takes under a
# second), so start-up, mesh reading, decomposition and the first AmgX
# setups cancel out. (OpenFOAM's ExecutionTime is the host's CPU time, which misses GPU work.)
# "To converge" runs the steady cases to residualControl 1e-5 (at most 3000 iterations) and reports
# the wall time of the whole run.
#
#   scripts\bench-gpu.ps1 -RuntimeRoot <FoamWin> -OutputDirectory <new folder> [-Sizes 32,64,100,128]
#       [-Cores 8] [-Steps 60] [-SkipConverge]
#
# Writes results.csv and results.md (with the hardware) to the output folder: attach results.md to
# an issue to share your GPU's numbers. Other load on the machine skews the timings; results.md
# records the CPU load when the run started.

$ErrorActionPreference = 'Stop'
# "32,64,100" arrives as one string through powershell -File
$sizeList = [int[]]@($Sizes -split '[,\s]+' | Where-Object { $_ } | ForEach-Object { [int]$_ })
$runtime = (Resolve-Path -LiteralPath $RuntimeRoot).Path
$fixtures = Join-Path $PSScriptRoot 'check-gpu/cases'
if (Test-Path -LiteralPath $OutputDirectory) { throw "Output directory already exists: $OutputDirectory" }
New-Item -ItemType Directory -Path $OutputDirectory | Out-Null
$output = (Resolve-Path -LiteralPath $OutputDirectory).Path
. (Join-Path $runtime 'of14-shell.ps1') -Quiet -Parallel
if (-not (Get-FoamWinCudaBin)) { throw 'No CUDA 12 runtime found: install the CUDA Toolkit 12 or set FOAMWIN_CUDA_BIN.' }
if (-not $env:FOAM_MPIEXEC) { throw 'MS-MPI not found: the CPU reference runs on several ranks.' }
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
if ($Cores -le 0) { $Cores = [Math]::Max(1, [Math]::Min(10, [int]$cpu.NumberOfCores)) }
$ErrorActionPreference = 'Continue'
$rows = New-Object System.Collections.Generic.List[object]

function New-Case([string]$Name, [string]$Fixture, [hashtable]$Mesh) {
    $case = Join-Path $output $Name
    Copy-Item -Recurse -LiteralPath (Join-Path $fixtures $Fixture) $case
    $bm = Join-Path $case 'system/blockMeshDict'
    (Get-Content -Raw $bm) -replace $Mesh.From, $Mesh.To | Set-Content $bm -Encoding ascii -NoNewline
    @('FoamFile { format ascii; class dictionary; object decomposeParDict; }',
      "numberOfSubdomains $Cores;", 'method scotch;') | Set-Content (Join-Path $case 'system/decomposeParDict') -Encoding ascii
    Push-Location $case; blockMesh *> log.blockMesh; Pop-Location
    return $case
}

function Edit-Text([string]$File, [string]$From, [string]$To) {
    $t = Get-Content -Raw -LiteralPath $File
    if ($t -notmatch $From) { throw "no '$From' in $File" }
    ($t -replace $From, $To) | Set-Content -LiteralPath $File -Encoding ascii -NoNewline
}

function Set-Entry([string]$Case, [string]$Dict, [string]$Entry, [string]$Value) {
    foamDictionary -entry $Entry -set $Value (Join-Path $Case $Dict) *> $null
}

# Production tolerances, not the tight ones the checks use.
function Set-Production([string]$Case, [bool]$Transient) {
    $f = Join-Path $Case 'system/fvSolution'
    Edit-Text $f 'p \{ solver GAMG; smoother GaussSeidel; tolerance 1e-12; relTol 0; \}' `
        $(if ($Transient) { 'p { solver GAMG; smoother GaussSeidel; tolerance 1e-6; relTol 0.05; } pFinal { solver GAMG; smoother GaussSeidel; tolerance 1e-6; relTol 0; }' }
          else { 'p { solver GAMG; smoother GaussSeidel; tolerance 1e-6; relTol 0.1; }' })
    if ($Transient) { Edit-Text $f 'pFinal \{ \$p; \}' '' }
    Edit-Text $f 'tolerance 1e-13; relTol 0;' 'tolerance 1e-6; relTol 0.1;'
}

# Run a command in a case; returns the wall time, the step count and whether it converged.
function Invoke-Bench([string]$Case, [string]$Label, [scriptblock]$Command, [int]$Ranks) {
    Push-Location $Case
    if ($Ranks -gt 1) { decomposePar -force *> log.decomposePar }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & $Command *>&1 | ForEach-Object { "$_" } | Out-File -FilePath log.run -Encoding ascii
    $rc = $LASTEXITCODE
    $sw.Stop()
    $steps = @(Select-String -LiteralPath log.run -Pattern '^Time = ').Count
    $converged = [bool](Select-String -LiteralPath log.run -Pattern 'converged in|solution converged' -Quiet)
    Pop-Location
    return [pscustomobject]@{ Label = $Label; Ok = ($rc -eq 0); Wall = $sw.Elapsed.TotalSeconds; PerStep = $null; Steps = $steps; Converged = $converged }
}

# Wall seconds per step: the same case run for 10 steps and for 10 + n steps; the difference over n.
# n starts at -Steps and grows tenfold (to at most 100 x -Steps) while the two runs differ by less
# than a second, which is start-up noise rather than a measurement. $Setup prepares a case for k steps.
function Measure-PerStep([string]$Name, [string]$Fixture, [hashtable]$Mesh, [scriptblock]$Setup,
                         [string]$Label, [scriptblock]$Command, [int]$Ranks) {
    $short = $null
    $n = $Steps
    while ($true) {
        $runs = foreach ($k in 10, (10 + $n)) {
            if ($k -eq 10 -and $short) { continue }
            $c = New-Case "$Name.$k" $Fixture $Mesh
            & $Setup $c $k
            Invoke-Bench $c $Label $Command $Ranks
        }
        if (-not $short) { $short, $long = $runs } else { $long = @($runs)[0] }
        $long.Ok = $short.Ok -and $long.Ok -and $long.Steps -gt $short.Steps
        $gap = $long.Wall - $short.Wall
        if (-not $long.Ok -or $gap -ge 1.0 -or $n -ge 100 * $Steps) { break }
        $n *= 10
    }
    $long.PerStep = if ($long.Ok -and $gap -ge 1.0) { $gap / ($long.Steps - $short.Steps) } else { $null }
    $long.Steps = $long.Steps - $short.Steps
    return $long
}

function Add-Row([string]$Case, [int]$Cells, [string]$Metric, $Run, [int]$Ranks) {
    $rows.Add([pscustomobject]@{
        case = $Case; cells = $Cells; solver = $Run.Label; ranks = $Ranks; metric = $Metric
        seconds = $(if ($Metric -eq 'per_step') { $Run.PerStep } else { $Run.Wall })
        steps = $Run.Steps; converged = $Run.Converged; ok = $Run.Ok })
    '{0,-10} {1,9:N0} cells  {2,-26} {3,2} rank(s)  {4,-11} {5}' -f $Case, $Cells, $Run.Label, $Ranks, $Metric,
        $(if (-not $Run.Ok) { 'FAILED' } elseif ($Metric -eq 'per_step' -and $null -eq $Run.PerStep) { 'too fast to time' } elseif ($Metric -eq 'per_step') { '{0:N4} s/step' -f $Run.PerStep } else { '{0:N1} s, {1} its{2}' -f $Run.Wall, $Run.Steps, $(if ($Run.Converged) { '' } else { ', not converged' }) })
}

$amgxLib = { param($case) Add-Content (Join-Path $case 'system/controlDict') 'libs ("libamgxSolvers.so");'; Set-Entry $case 'system/fvSolution' 'solvers/p/solver' 'AmgX'; Set-Entry $case 'system/fvSolution' 'solvers/pFinal/solver' 'AmgX' }
$cubeMesh = { param($n) @{ From = '\(24 24 24\)'; To = "($n $n $n)" } }
$runFoam = { & $env:FOAM_MPIEXEC -n $Cores foamRun.exe -parallel }
$steady = { param($c, $k) Set-Production $c $false; Set-Entry $c 'system/controlDict' 'endTime' "$k"; Set-Entry $c 'system/controlDict' 'writeInterval' "$k" }
$load = [int](Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average

foreach ($n in $sizeList) {
    $cells = $n * $n * $n
    # ---------------------------------------------------------------- steady cavity, per step
    foreach ($s in @(
        @{ Label = "foamRun (GAMG)"; Ranks = $Cores; Cmd = $runFoam },
        @{ Label = 'gpuSimpleFoam'; Ranks = 1; Cmd = { gpuSimpleFoam } })) {
        $r = Measure-PerStep "cavity$n.$($s.Label -replace '\W', '')" 'cavity3d' (& $cubeMesh $n) $steady $s.Label $s.Cmd $s.Ranks
        Add-Row 'cavity' $cells 'per_step' $r $s.Ranks
    }
    # ---------------------------------------------------------------- steady cavity, to converge
    if (-not $SkipConverge) {
        foreach ($s in @(
            @{ Label = "foamRun (GAMG)"; Ranks = $Cores; Cmd = $runFoam },
            @{ Label = 'gpuSimpleFoam'; Ranks = 1; Cmd = { gpuSimpleFoam } },
            @{ Label = 'coupledSimpleFoamAmgX'; Ranks = 1; Cmd = { coupledSimpleFoamAmgX } })) {
            $c = New-Case "cavity$n.conv.$($s.Label -replace '\W', '')" 'cavity3d' (& $cubeMesh $n)
            Set-Production $c $false
            Set-Entry $c 'system/controlDict' 'endTime' '3000'
            Set-Entry $c 'system/controlDict' 'writeInterval' '3000'
            Edit-Text (Join-Path $c 'system/fvSolution') 'pRefValue 0;' 'pRefValue 0; residualControl { p 1e-5; U 1e-5; }'
            Edit-Text (Join-Path $c 'system/fvSolution') 'linearSolver SparseLU;\s*residualControl \{ U 1e-11; p 1e-11; \}' `
                'linearSolver AmgX; residualControl { U 1e-5; p 1e-5; }'
            Add-Row 'cavity' $cells 'to_converge' (Invoke-Bench $c $s.Label $s.Cmd $s.Ranks) $s.Ranks
        }
    }
    # ---------------------------------------------------------------- kEpsilon duct, per step
    $m = [Math]::Max(8, [int][Math]::Round($n / 2))
    $ductMesh = @{ From = '\(60 12 12\)'; To = "($(5 * $m) $m $m)" }
    foreach ($s in @(
        @{ Label = "foamRun (GAMG)"; Ranks = $Cores; Cmd = $runFoam },
        @{ Label = 'gpuSimpleFoam'; Ranks = 1; Cmd = { gpuSimpleFoam } })) {
        $r = Measure-PerStep "duct$m.$($s.Label -replace '\W', '')" 'ductKE' $ductMesh $steady $s.Label $s.Cmd $s.Ranks
        Add-Row 'duct' (5 * $m * $m * $m) 'per_step' $r $s.Ranks
    }
    # ---------------------------------------------------------------- transient cavity, per step
    $dt = (0.05 / $n).ToString('R')
    foreach ($s in @(
        @{ Label = "foamRun (GAMG)"; Ranks = $Cores; Cmd = $runFoam; AmgX = $false },
        @{ Label = 'foamRun, solver AmgX'; Ranks = 1; Cmd = { foamRun }; AmgX = $true },
        @{ Label = 'foamRun, solver AmgX'; Ranks = $Cores; Cmd = $runFoam; AmgX = $true })) {
        $script:amgxNow = $s.AmgX
        $setup = {
            param($c, $k)
            Set-Production $c $true
            if ($script:amgxNow) { & $amgxLib $c }
            Set-Entry $c 'system/controlDict' 'deltaT' $dt
            Set-Entry $c 'system/controlDict' 'endTime' ([double]$dt * $k).ToString('R')
            Set-Entry $c 'system/controlDict' 'writeInterval' "$k"
        }
        $r = Measure-PerStep "transient$n.$($s.Ranks).$($s.Label -replace '\W', '')" 'cavityTransient' (& $cubeMesh $n) $setup $s.Label $s.Cmd $s.Ranks
        Add-Row 'transient' $cells 'per_step' $r $s.Ranks
    }
}

# ------------------------------------------------------------------------------------- report

$rows | Export-Csv -LiteralPath (Join-Path $output 'results.csv') -NoTypeInformation -Encoding ascii
$gpu = (& nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader 2>$null | Select-Object -First 1)
$md = New-Object System.Collections.Generic.List[string]
$md.Add('# FoamWin GPU benchmark')
$md.Add('')
$md.Add("- GPU: $gpu")
$md.Add("- CPU: $($cpu.Name.Trim()), $($cpu.NumberOfCores) cores / $($cpu.NumberOfLogicalProcessors) threads; CPU runs on $Cores MS-MPI ranks")
$md.Add("- CUDA runtime: $(Get-FoamWinCudaBin)")
$md.Add("- FoamWin: $runtime")
$md.Add("- CPU load when the run started: $load %")
$md.Add("- $(Get-Date -Format 'yyyy-MM-dd HH:mm'); wall seconds per step from runs of 10 and 10 + $Steps steps")
foreach ($group in ($rows | Group-Object case, metric)) {
    $first = $group.Group[0]
    $md.Add('')
    $md.Add("## $($first.case), $(if ($first.metric -eq 'per_step') { 'seconds per step' } else { 'wall seconds to residualControl 1e-5' })")
    $md.Add('')
    $md.Add('| Cells | Solver | Ranks | Seconds | Steps | Against foamRun |')
    $md.Add('| ---: | --- | ---: | ---: | ---: | ---: |')
    foreach ($size in ($group.Group | Group-Object cells)) {
        $ref = $size.Group | Where-Object { $_.solver -eq 'foamRun (GAMG)' -and $_.ok } | Select-Object -First 1
        foreach ($r in $size.Group) {
            $ratio = if ($r.ok -and $r.seconds -and $ref -and $ref.seconds -and $r.solver -ne $ref.solver -and $r.seconds -gt 0) { '{0:N2}x' -f ($ref.seconds / $r.seconds) } else { '' }
            $sec = if (-not $r.ok) { 'failed' } elseif ($null -eq $r.seconds -or '' -eq $r.seconds) { 'too fast to time' } elseif ($r.metric -eq 'per_step') { '{0:N4}' -f $r.seconds } else { '{0:N1}{1}' -f $r.seconds, $(if ($r.converged) { '' } else { ' (not converged)' }) }
            $md.Add(('| {0:N0} | {1} | {2} | {3} | {4} | {5} |' -f [int]$r.cells, $r.solver, $r.ranks, $sec, $r.steps, $ratio))
        }
    }
    # crossover: the smallest size from which a GPU solver is faster than foamRun
    foreach ($solver in ($group.Group | Where-Object { $_.solver -ne 'foamRun (GAMG)' } | Group-Object solver, ranks)) {
        $wins = foreach ($r in ($solver.Group | Sort-Object { [int]$_.cells })) {
            $ref = $group.Group | Where-Object { $_.cells -eq $r.cells -and $_.solver -eq 'foamRun (GAMG)' -and $_.ok } | Select-Object -First 1
            if ($ref -and $ref.seconds -and $r.ok -and $r.seconds -and $r.seconds -lt $ref.seconds) { [int]$r.cells }
        }
        $s0 = $solver.Group[0]
        $md.Add('')
        $md.Add($(if ($wins) { "- $($s0.solver) ($($s0.ranks) $(if ($s0.ranks -eq 1) { 'rank' } else { 'ranks' })) is faster than foamRun from $('{0:N0}' -f ($wins | Measure-Object -Minimum).Minimum) cells." }
                  else { "- $($s0.solver) ($($s0.ranks) $(if ($s0.ranks -eq 1) { 'rank' } else { 'ranks' })) is not faster than foamRun at any size measured." }))
    }
}
$md | Set-Content -LiteralPath (Join-Path $output 'results.md') -Encoding ascii
''
Get-Content (Join-Path $output 'results.md')
