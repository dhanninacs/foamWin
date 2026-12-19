param(
    [Parameter(Mandatory = $true)][string]$RuntimeRoot,
    [Parameter(Mandatory = $true)][string]$OutputDirectory,
    [switch]$SkipParallel
)
# Regression checks for FoamWin's GPU solvers against CPU OpenFOAM (foamWin issue #12).
#
# Each check runs a reference and the solver under test on the same small case, then compares the
# written fields cell by cell: the largest difference, relative to the largest reference value, must
# be within the check's tolerance. Each check also runs a control: the solver under test on the case
# with one physical property raised by 1%. The control must fail its comparison; a control that
# passes means the check can no longer fail, and the suite fails.
#
# Tolerances come from measurement (see "measured" beside each one) and are never widened to make a
# check pass. The cases are in scripts/check-gpu/cases and are meshed here with blockMesh.
#
#   scripts\check-gpu.ps1 -RuntimeRoot <FoamWin install or extracted ZIP> -OutputDirectory <new folder>
#
# Prints one line per check and a summary, and exits 1 if any check or control fails. GPU checks are
# reported as SKIP when the CUDA runtime is not found; -SkipParallel skips the MS-MPI check.

$ErrorActionPreference = 'Stop'
$runtime = (Resolve-Path -LiteralPath $RuntimeRoot).Path
$fixtures = Join-Path $PSScriptRoot 'check-gpu/cases'
if (Test-Path -LiteralPath $OutputDirectory) { throw "Output directory already exists: $OutputDirectory" }
New-Item -ItemType Directory -Path $OutputDirectory | Out-Null
$output = (Resolve-Path -LiteralPath $OutputDirectory).Path
. (Join-Path $runtime 'of14-shell.ps1') -Quiet -Parallel
$ErrorActionPreference = 'Continue'
$haveGpu = [bool](Get-FoamWinCudaBin) -and (Test-Path -LiteralPath "$env:FOAM_APPBIN/amgx/coupledSimpleFoam.exe")
$haveMpi = [bool]$env:FOAM_MPIEXEC -and -not $SkipParallel
$results = New-Object System.Collections.Generic.List[object]
$runs = @{}

# ------------------------------------------------------------------------------------- cases

function New-Case([string]$Name, [string]$Fixture) {
    # "cavity3d@12": the cavity3d fixture with a 12^3 mesh in place of its 24^3
    $cells = $null
    if ($Fixture -match "^(.+)@(\d+)$") { $Fixture = $Matches[1]; $cells = [int]$Matches[2] }
    $case = Join-Path $output $Name
    Copy-Item -Recurse -LiteralPath (Join-Path $fixtures $Fixture) $case
    if ($cells) {
        $bm = Join-Path $case "system/blockMeshDict"
        (Get-Content -Raw -LiteralPath $bm) -replace "\(24 24 24\)", "($cells $cells $cells)" | Set-Content -LiteralPath $bm -Encoding ascii -NoNewline
    }
    Push-Location $case
    blockMesh *> log.blockMesh
    if (Test-Path 'system/topoSetDict') {
        # a multi-region case: the solid zone becomes its own region
        topoSet -dict system/topoSetDict *> log.topoSet
        splitMeshRegions -cellZones solid -defaultRegion fluid -noFields *> log.splitMeshRegions
        Copy-Item 'constant/fluid.orig/*' 'constant/fluid/'
        Copy-Item 'constant/solid.orig/*' 'constant/solid/'
    }
    Pop-Location
    return $case
}

# Multiply the last number of an entry (for example "nu [0 2 -1 0 0 0 0] 0.01;") by $Factor.
function Set-Scaled([string]$File, [string]$Key, [double]$Factor) {
    $text = Get-Content -Raw -LiteralPath $File
    $pattern = '(?m)^(\s*' + [regex]::Escape($Key) + '\b[^;]*?)([-+]?[0-9.]+(?:[eE][-+]?[0-9]+)?)(\s*;)'
    if ($text -notmatch $pattern) { throw "No entry $Key in $File" }
    $text = [regex]::Replace($text, $pattern, {
        param($m) $m.Groups[1].Value + ([double]$m.Groups[2].Value * $Factor).ToString('R') + $m.Groups[3].Value
    }, 1)
    Set-Content -LiteralPath $File -Value $text -Encoding ascii -NoNewline
}

function Set-Entry([string]$Case, [string]$Dict, [string]$Entry, [string]$Value) {
    foamDictionary -entry $Entry -set $Value (Join-Path $Case $Dict) *> $null
}

function Remove-Entry([string]$Case, [string]$Dict, [string]$Entry) {
    foamDictionary -entry $Entry -remove (Join-Path $Case $Dict) *> $null
}

function Add-AmgXLib([string]$Case) {
    Add-Content -LiteralPath (Join-Path $Case 'system/controlDict') 'libs ("libamgxSolvers.so");'
}

# Run a solver in a case; $Command is a scriptblock run in the case folder, its output to log.run.
function Invoke-Run([string]$Case, [scriptblock]$Command) {
    Push-Location $Case
    $sw = [Diagnostics.Stopwatch]::StartNew()
    # ASCII, not Windows PowerShell's default UTF-16, so the logs can be searched with any tool
    & $Command *>&1 | ForEach-Object { "$_" } | Out-File -FilePath log.run -Encoding ascii
    $rc = $LASTEXITCODE
    $sw.Stop()
    Pop-Location
    return [pscustomobject]@{ Case = $Case; Ok = ($rc -eq 0); Seconds = $sw.Elapsed.TotalSeconds }
}

# ------------------------------------------------------------------------------------- fields

function Get-LatestTime([string]$Case) {
    $times = Get-ChildItem -LiteralPath $Case -Directory |
        Where-Object { $_.Name -match '^[0-9.eE+-]+$' -and $_.Name -ne '0' } |
        ForEach-Object { [double]$_.Name }
    if (-not $times) { return $null }
    $t = ($times | Measure-Object -Maximum).Maximum
    return (Get-ChildItem -LiteralPath $Case -Directory | Where-Object { $_.Name -match '^[0-9.eE+-]+$' -and [double]$_.Name -eq $t } | Select-Object -First 1).Name
}

# The internal field as a flat array of doubles (vector components in order).
function Read-Field([string]$Case, [string]$Field, [string]$Region) {
    $time = Get-LatestTime $Case
    if (-not $time) { throw "no time directory in $Case" }
    $path = if ($Region) { Join-Path $Case "$time/$Region/$Field" } else { Join-Path $Case "$time/$Field" }
    $text = Get-Content -Raw -LiteralPath $path
    $m = [regex]::Match($text, 'internalField\s+nonuniform\s+List<\w+>\s*(\d+)\s*\(')
    if (-not $m.Success) { throw "$path has no nonuniform ASCII internalField" }
    $start = $m.Index + $m.Length
    $end = $text.IndexOf("`n)", $start)
    $body = $text.Substring($start, $end - $start)
    $nums = [regex]::Matches($body, '[-+]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][-+]?[0-9]+)?')
    $values = New-Object double[] $nums.Count
    for ($i = 0; $i -lt $nums.Count; $i++) { $values[$i] = [double]$nums[$i].Value }
    return , $values
}

# max |a - b| / max |b| over a field; with -Rms, rms(a - b) / max |b|
function Get-RelDiff([double[]]$A, [double[]]$B, [switch]$Rms) {
    if ($A.Length -ne $B.Length) { return [double]::PositiveInfinity }
    $d = 0.0; $s = 0.0; $q = 0.0
    for ($i = 0; $i -lt $A.Length; $i++) {
        $x = [math]::Abs($A[$i] - $B[$i]); if ($x -gt $d) { $d = $x }; $q += $x * $x
        $y = [math]::Abs($B[$i]); if ($y -gt $s) { $s = $y }
    }
    if ($Rms -and $A.Length -gt 0) { $d = [math]::Sqrt($q / $A.Length) }
    if ($s -eq 0) { return $d }
    return $d / $s
}

# The worst relative difference over the fields (each "field" or "region/field").
function Compare-Cases([string]$Test, [string]$Ref, [string[]]$Fields, [switch]$Rms) {
    $worst = 0.0; $which = ''
    foreach ($f in $Fields) {
        $region = $null; $name = $f
        if ($f.Contains('/')) { $region, $name = $f.Split('/') }
        try { $r = Get-RelDiff (Read-Field $Test $name $region) (Read-Field $Ref $name $region) -Rms:$Rms }
        catch { return [pscustomobject]@{ Diff = [double]::PositiveInfinity; Field = "$f ($($_.Exception.Message))" } }
        if ($r -gt $worst -or $which -eq '') { $worst = $r; $which = $f }
    }
    return [pscustomobject]@{ Diff = $worst; Field = $which }
}

# ------------------------------------------------------------------------------------- checks

# A check: the reference run, the run under test, and the control (the run under test with one
# property raised by 1%). $Prepare sets up a case for the run under test; $Perturb applies the 1%.
function Invoke-Check {
    param([string]$Name, [string]$Fixture, [string[]]$Fields, [double]$Tolerance,
          [scriptblock]$Ref, [scriptblock]$Test, [scriptblock]$Prepare, [scriptblock]$Perturb,
          [string]$RefKey, [switch]$Gpu, [switch]$Mpi, [switch]$Reconstruct, [switch]$Rms)
    if ($Gpu -and -not $haveGpu) { $results.Add([pscustomobject]@{ Check = $Name; Result = 'SKIP'; Detail = 'no CUDA runtime or no bin/amgx' }); return }
    if ($Mpi -and -not $haveMpi) { $results.Add([pscustomobject]@{ Check = $Name; Result = 'SKIP'; Detail = 'no MS-MPI (or -SkipParallel)' }); return }
    $tag = $Name -replace '[^A-Za-z0-9]+', '_'

    # the reference, shared between checks that name the same $RefKey
    if ($RefKey -and $runs.ContainsKey($RefKey)) { $refRun = $runs[$RefKey] }
    else {
        $refCase = New-Case "$tag.ref" $Fixture
        $refRun = Invoke-Run $refCase $Ref
        if ($Reconstruct) { Push-Location $refCase; reconstructPar -latestTime *> log.reconstructPar; Pop-Location }
        if ($RefKey) { $runs[$RefKey] = $refRun }
    }
    $testCase = New-Case "$tag.test" $Fixture
    if ($Prepare) { & $Prepare $testCase }
    $testRun = Invoke-Run $testCase $Test
    $ctrlCase = New-Case "$tag.control" $Fixture
    if ($Prepare) { & $Prepare $ctrlCase }
    & $Perturb $ctrlCase
    $ctrlRun = Invoke-Run $ctrlCase $Test
    if ($Reconstruct) {
        foreach ($c in $testCase, $ctrlCase) { Push-Location $c; reconstructPar -latestTime *> log.reconstructPar; Pop-Location }
    }

    if (-not $refRun.Ok) { $results.Add([pscustomobject]@{ Check = $Name; Result = 'FAIL'; Detail = "reference run failed: $($refRun.Case)\log.run" }); return }
    if (-not $testRun.Ok) { $results.Add([pscustomobject]@{ Check = $Name; Result = 'FAIL'; Detail = "run failed: $testCase\log.run" }); return }
    $c = Compare-Cases $testCase $refRun.Case $Fields -Rms:$Rms
    $k = if ($ctrlRun.Ok) { Compare-Cases $ctrlCase $refRun.Case $Fields -Rms:$Rms } else { [pscustomobject]@{ Diff = [double]::PositiveInfinity; Field = 'run failed' } }
    $pass = $c.Diff -le $Tolerance
    $controlFails = $k.Diff -gt $Tolerance
    $result = if ($pass -and $controlFails) { 'PASS' } elseif (-not $controlFails) { 'FAIL' } else { 'FAIL' }
    $detail = '{0:E1}{6} ({1}), tolerance {2:E0}; control {3:E1}{4}; {5:N1} s' -f $c.Diff, $c.Field, $Tolerance, $k.Diff,
        $(if ($controlFails) { ' fails, as it must' } else { ' PASSES: the check cannot fail' }), $testRun.Seconds, $(if ($Rms) { ' rms' } else { '' })
    $results.Add([pscustomobject]@{ Check = $Name; Result = $result; Detail = $detail })
}

$nuCase = { param($case) Set-Scaled (Join-Path $case 'constant/physicalProperties') 'nu' 1.01 }

# 1. gpuSimpleFoam, laminar: foamRun and gpuSimpleFoam, 100 SIMPLE iterations from rest. measured 1.5e-12 (control 9.7e-3)
#    The fixture's COUPLED dictionary is removed for gpuSimpleFoam: from gpuSimpleFoam c3c64eb on, a
#    COUPLED dictionary switches it to the coupled p-U mode, which check 10 covers.
Invoke-Check -Name 'gpuSimpleFoam laminar vs foamRun' -Fixture 'cavity3d' -Fields 'p', 'U' -Tolerance 1e-9 -Gpu `
    -RefKey 'cavity3d.foamRun100' -Ref { foamRun } `
    -Prepare { param($case) Remove-Entry $case 'system/fvSolution' 'COUPLED' } `
    -Test { gpuSimpleFoam } -Perturb $nuCase

# 2. gpuSimpleFoam, kEpsilon with wall functions: 30 SIMPLE iterations from the initial field. measured 2.6e-10 in nut (control 4.0e-3)
Invoke-Check -Name 'gpuSimpleFoam kEpsilon vs foamRun' -Fixture 'ductKE' -Fields 'p', 'U', 'k', 'epsilon', 'nut' -Tolerance 1e-8 -Gpu `
    -Ref { foamRun } -Test { gpuSimpleFoam } -Perturb $nuCase

# 3. coupledSimpleFoam (CPU, SparseLU) and foamRun, both converged: the coupled solver's fixed point
#    is SIMPLE's once rhieChowFactor is SIMPLE's U relaxation, 0.7 (coupledSimpleFoam doc/USAGE.md 8.3;
#    with the default 1.0 they differ by 4e-2 on this mesh, a discretisation difference, not an error).
#    What remains (max 1.9e-3) sits in the cells at the lid's corners and fades within three layers, so
#    this check compares the rms difference over the field. measured rms 2.3e-4 (control 1.4e-3): the
#    loosest check, about 2.5x from both, so it catches a wrong answer, not a 1e-4 drift.
#    Checks 3 and 4 use a 12^3 cavity: the direct solve on 24^3 takes ~25 s an iteration.
$convergeSimple = {
    param($case)
    Set-Entry $case 'system/controlDict' 'endTime' '20000'
    $f = Join-Path $case 'system/fvSolution'
    (Get-Content -Raw -LiteralPath $f) -replace 'pRefValue 0;', 'pRefValue 0; residualControl { p 1e-10; U 1e-11; }' |
        Set-Content -LiteralPath $f -Encoding ascii -NoNewline
}
Invoke-Check -Name 'coupledSimpleFoam (CPU) vs foamRun, converged' -Fixture 'cavity3d@12' -Fields 'p', 'U' -Tolerance 5e-4 -Rms `
    -RefKey 'cavity3d12.foamRunConverged' -Ref { & $convergeSimple (Get-Location).Path; foamRun } `
    -Prepare { param($case) Set-Entry $case 'system/fvSolution' 'COUPLED/rhieChowFactor' '0.7' } `
    -Test { coupledSimpleFoam } -Perturb $nuCase

# 4. coupledSimpleFoam's AmgX build against its CPU build (SparseLU). measured 6.5e-15 (control 9.5e-3)
Invoke-Check -Name 'coupledSimpleFoamAmgX vs coupledSimpleFoam (CPU)' -Fixture 'cavity3d@12' -Fields 'p', 'U' -Tolerance 1e-10 -Gpu `
    -RefKey 'cavity3d12.coupledCpu' -Ref { coupledSimpleFoam } `
    -Prepare { param($case) Set-Entry $case 'system/fvSolution' 'COUPLED/linearSolver' 'AmgX' } `
    -Test { coupledSimpleFoamAmgX } -Perturb $nuCase

# 5. Conjugate heat transfer, cyclic: the AmgX build (coupled and conjugate systems on the GPU)
#    against the CPU build (SparseLU, Eigen). The control raises the solid's conductivity. measured 1.2e-8
#    in fluid/T on win.18 (control 6.9e-5): AmgX stops at its tolerance, the direct solve does not.
#    Both runs take a fixed 40 outer iterations (unreachable residualControl): stopping on residuals let the
#    two builds stop one iteration apart (11 and 12 on win.18), a 3.4e-6 difference that is the
#    stopping criterion, not the solve.
$fixedOuter = {
    param($case)
    Set-Entry $case 'system/fluid/fvSolution' 'COUPLED/residualControl' '{ U 1e-30; p 1e-30; T 1e-30; }'
    Set-Entry $case 'system/fluid/fvSolution' 'COUPLED/nOuterIterations' '40'
    Set-Entry $case 'system/controlDict' 'endTime' '40'
    Set-Entry $case 'system/controlDict' 'writeInterval' '40'
}
Invoke-Check -Name 'conjugate: AmgX vs CPU (cyclicConjugate)' -Fixture 'cyclicConjugate' `
    -Fields 'fluid/T', 'solid/T', 'fluid/U', 'fluid/p' -Tolerance 1e-7 -Gpu `
    -Ref { & $fixedOuter (Get-Location).Path; coupledSimpleFoam -region fluid } `
    -Prepare {
        param($case)
        & $fixedOuter $case
        Set-Entry $case 'system/fluid/fvSolution' 'COUPLED/linearSolver' 'AmgX'
        Set-Entry $case 'system/fluid/fvSolution' 'COUPLED/conjugateSolver' 'AmgX'
    } `
    -Test { coupledSimpleFoamAmgX -region fluid } `
    -Perturb { param($case) Set-Scaled (Join-Path $case 'constant/solid/physicalProperties') 'kappa' 1.01 }

# 6. solver AmgX (libamgxSolvers) in foamRun, transient, serial, against GAMG. measured 2.7e-12 (control 9.7e-3)
$amgxP = { param($case) Add-AmgXLib $case; Set-Entry $case 'system/fvSolution' 'solvers/p/solver' 'AmgX' }
Invoke-Check -Name 'solver AmgX vs GAMG, serial' -Fixture 'cavityTransient' -Fields 'p', 'U' -Tolerance 1e-9 -Gpu `
    -Ref { foamRun } -Prepare $amgxP -Test { foamRun } -Perturb $nuCase

# 7. solver AmgX under -parallel (MS-MPI, 2 ranks) against GAMG on the same decomposition. measured 2.0e-12 (control 9.7e-3)
Invoke-Check -Name 'solver AmgX vs GAMG, 2 ranks' -Fixture 'cavityTransient' -Fields 'p', 'U' -Tolerance 1e-9 -Gpu -Mpi -Reconstruct `
    -Ref { decomposePar -force *> log.decomposePar; & $env:FOAM_MPIEXEC -n 2 foamRun.exe -parallel } `
    -Prepare $amgxP `
    -Test { decomposePar -force *> log.decomposePar; & $env:FOAM_MPIEXEC -n 2 foamRun.exe -parallel } `
    -Perturb $nuCase

# 8-9. solver gpuAMG (libgpuAMGSolvers, gpuSimpleFoam's own AMG) in foamRun, as 6-7, from the first
#      FoamWin build that ships it. measured on Linux 2.7e-12 and, 2 ranks, 2.0e-12 (control 9.7e-3)
$haveGpuAmg = $haveGpu -and (Test-Path -LiteralPath "$env:FOAM_APPBIN/amgx/libgpuAMGSolvers.dll")
$gpuAmgP = {
    param($case)
    Add-Content -LiteralPath (Join-Path $case 'system/controlDict') 'libs ("libgpuAMGSolvers.so");'
    Set-Entry $case 'system/fvSolution' 'solvers/p/solver' 'gpuAMG'
}
if ($haveGpuAmg) {
    Invoke-Check -Name 'solver gpuAMG vs GAMG, serial' -Fixture 'cavityTransient' -Fields 'p', 'U' -Tolerance 1e-9 -Gpu `
        -Ref { foamRun } -Prepare $gpuAmgP -Test { foamRun } -Perturb $nuCase
    Invoke-Check -Name 'solver gpuAMG vs GAMG, 2 ranks' -Fixture 'cavityTransient' -Fields 'p', 'U' -Tolerance 1e-9 -Gpu -Mpi -Reconstruct `
        -Ref { decomposePar -force *> log.decomposePar; & $env:FOAM_MPIEXEC -n 2 foamRun.exe -parallel } `
        -Prepare $gpuAmgP `
        -Test { decomposePar -force *> log.decomposePar; & $env:FOAM_MPIEXEC -n 2 foamRun.exe -parallel } `
        -Perturb $nuCase
}
else {
    foreach ($n in 'solver gpuAMG vs GAMG, serial', 'solver gpuAMG vs GAMG, 2 ranks') {
        $results.Add([pscustomobject]@{ Check = $n; Result = 'SKIP'; Detail = 'no bin/amgx/libgpuAMGSolvers.dll' })
    }
}

# 10. gpuSimpleFoam's coupled p-U mode (a COUPLED dictionary; block gpuAMG on the GPU, from
#     gpuSimpleFoam c3c64eb) against coupledSimpleFoam's CPU build, both converged to the fixture's
#     residualControl. measured 1.0e-13 in p on win.18 (control 9.5e-3)
if ($haveGpu) {
    Invoke-Check -Name 'gpuSimpleFoam coupled mode vs coupledSimpleFoam' -Fixture 'cavity3d@12' -Fields 'p', 'U' -Tolerance 1e-9 -Gpu `
        -RefKey 'cavity3d12.coupledCpu' -Ref { coupledSimpleFoam } -Test { gpuSimpleFoam } -Perturb $nuCase
}
else {
    $results.Add([pscustomobject]@{ Check = 'gpuSimpleFoam coupled mode vs coupledSimpleFoam'; Result = 'SKIP'; Detail = 'no CUDA runtime or no bin/amgx' })
}

# 11-12. gpuPimpleFoam (transient PISO on the GPU, from the first FoamWin build that ships it) against
#        foamRun on the transient cavity, Euler and backward. measured natively (RTX 4000 Ada) 5.5e-12
#        and 7.1e-12 (controls 9.7e-3)
$havePimple = $haveGpu -and (Test-Path -LiteralPath "$env:FOAM_APPBIN/amgx/gpuPimpleFoam.exe")
$backwardP = { param($case) Set-Entry $case 'system/fvSchemes' 'ddtSchemes/default' 'backward' }
if ($havePimple) {
    Invoke-Check -Name 'gpuPimpleFoam vs foamRun, Euler' -Fixture 'cavityTransient' -Fields 'p', 'U' -Tolerance 1e-9 -Gpu `
        -Ref { foamRun } -Test { gpuPimpleFoam } -Perturb $nuCase
    Invoke-Check -Name 'gpuPimpleFoam vs foamRun, backward' -Fixture 'cavityTransient' -Fields 'p', 'U' -Tolerance 1e-9 -Gpu `
        -Ref { & $backwardP (Get-Location).Path; foamRun } -Prepare $backwardP -Test { gpuPimpleFoam } -Perturb $nuCase
}
else {
    foreach ($n in 'gpuPimpleFoam vs foamRun, Euler', 'gpuPimpleFoam vs foamRun, backward') {
        $results.Add([pscustomobject]@{ Check = $n; Result = 'SKIP'; Detail = 'no bin/amgx/gpuPimpleFoam.exe' })
    }
}

# ------------------------------------------------------------------------------------- report

''
$results | ForEach-Object { '{0,-4}  {1,-50} {2}' -f $_.Result, $_.Check, $_.Detail }
$failed = @($results | Where-Object Result -eq 'FAIL').Count
$skipped = @($results | Where-Object Result -eq 'SKIP').Count
''
'{0} checks: {1} passed, {2} failed, {3} skipped. Cases and logs: {4}' -f $results.Count,
    @($results | Where-Object Result -eq 'PASS').Count, $failed, $skipped, $output
if ($failed -gt 0) { exit 1 }
