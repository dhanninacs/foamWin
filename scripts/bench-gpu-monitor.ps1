param(
    [Parameter(Mandatory = $true)][string]$RuntimeRoot,
    [Parameter(Mandatory = $true)][string]$OutputDirectory,
    [ValidateRange(8, 192)][int]$Size = 64,
    [ValidateRange(2, 10000)][int]$Steps = 100
)

# Compare identical gpuAMG cases with and without a diagnostic function object.
# Keep the original fixture untouched and retain both logs for inspection.
$ErrorActionPreference = 'Stop'
$runtime = (Resolve-Path -LiteralPath $RuntimeRoot).Path
$fixture = Join-Path $PSScriptRoot 'check-gpu/cases/cavity3d'
$output = (New-Item -ItemType Directory -Path $OutputDirectory).FullName
. (Join-Path $runtime 'of14-shell.ps1') -Quiet
$ErrorActionPreference = 'Stop'

foreach ($mode in 'monitored', 'solverOnly') {
    $ErrorActionPreference = 'Stop'
    $case = Join-Path $output $mode
    Copy-Item -Recurse -LiteralPath $fixture -Destination $case
    Push-Location $case
    try {
        $mesh = 'system/blockMeshDict'
        (Get-Content -Raw $mesh).Replace('(24 24 24)', "($Size $Size $Size)") |
            Set-Content $mesh -Encoding ascii
        foreach ($key in 'endTime', 'writeInterval') {
            foamDictionary -entry $key -set $Steps system/controlDict | Out-Null
            if ($LASTEXITCODE) { throw "Cannot set $key" }
        }
        foamDictionary -entry COUPLED -remove system/fvSolution | Out-Null
        if ($LASTEXITCODE) { throw 'Cannot remove COUPLED' }
        foamDictionary -entry solvers/p/gpuAMG -set yes system/fvSolution | Out-Null
        if ($LASTEXITCODE) { throw 'Cannot select gpuAMG' }
        Add-Content system/controlDict -Encoding ascii -Value @"
functions
{
    maxSpeed
    {
        type volFieldValue;
        libs ("libfieldFunctionObjects.so");
        operation maxMag;
        select all;
        fields (U);
        writeFields false;
        writeControl timeStep;
        writeInterval 1;
        log false;
    }
}
"@
        # Windows PowerShell 5.1 turns redirected stderr into a terminating error under 'Stop',
        # which would cut the log short. The exit codes are checked instead.
        $ErrorActionPreference = 'Continue'
        blockMesh *> log.blockMesh
        if ($LASTEXITCODE) { throw "Check $case/log.blockMesh" }
        $options = @()
        if ($mode -eq 'solverOnly') { $options = @('-noFunctionObjects') }
        $timer = [Diagnostics.Stopwatch]::StartNew()
        gpuSimpleFoam @options *> log.run
        $timer.Stop()
        if ($LASTEXITCODE -or @(Select-String -Path log.run -Pattern '^gpuAMG: +Solving for p,').Count -ne $Steps) {
            throw "Expected $Steps gpuAMG pressure solves. Check $case/log.run"
        }
        $monitored = Test-Path 'postProcessing/maxSpeed/*/*.dat'
        if ($monitored -ne ($mode -eq 'monitored')) { throw "Unexpected monitor output in $case" }
        foreach ($field in 'U', 'p') {
            if (!(Test-Path "$Steps/$field")) { throw "Missing $case/$Steps/$field" }
        }
        # Recover just the last diagnostic outside the timed solve.
        if (!$monitored) {
            foamPostProcess -latestTime -fields '(U p)' *> log.sample
            if ($LASTEXITCODE) { throw "Check $case/log.sample" }
        }
        $samples = @(Get-Content 'postProcessing/maxSpeed/*/*.dat' -ErrorAction Stop |
            Where-Object { $_ -match '^\s*[1-9]' })
        $expected = if ($monitored) { $Steps } else { 1 }
        if ($samples.Count -ne $expected) { throw "Expected $expected samples in $case" }
        $time, $speed = $samples[-1].Trim() -split '\s+'
        if ([double]$time -ne $Steps -or !([double]$speed -gt 0)) { throw "Invalid last sample in $case" }
        if ($monitored) { $reference = [double]$speed }
        elseif ([math]::Abs([double]$speed - $reference) -gt 1e-6 * $reference) {
            throw "Final maximum speeds differ: $reference vs $speed"
        }
        $last = Select-String -Path log.run -Pattern 'LoopTime = ([0-9.eE+-]+) s' | Select-Object -Last 1
        [pscustomobject]@{
            Mode = $mode
            Cells = $Size * $Size * $Size
            Steps = $Steps
            WallSeconds = $timer.Elapsed.TotalSeconds
            LoopSeconds = $(if ($last) { [double]$last.Matches[0].Groups[1].Value })
            MaxSpeed = [double]$speed
        }
    } finally {
        Pop-Location
    }
}
