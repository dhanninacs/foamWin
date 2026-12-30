param([switch]$Quiet, [switch]$Parallel)
$ErrorActionPreference = 'Stop'
$foamRoot = $PSScriptRoot
if (Test-Path (Join-Path $foamRoot 'OpenFOAM-14/etc/configDict')) {
    $foamRoot = Join-Path $foamRoot 'OpenFOAM-14'
}
if (-not (Test-Path (Join-Path $foamRoot 'etc/configDict'))) {
    throw "OpenFOAM etc/configDict was not found beside this launcher."
}
# OpenFOAM fileName rejects whitespace. Keep files in place and pass a junction
# with a whitespace-free spelling to native programs.
function global:ConvertTo-OpenFOAMPath([string]$Path) {
    $resolved = (Resolve-Path -LiteralPath $Path).Path
    if ($resolved -notmatch '\s') { return $resolved.Replace('\', '/') }
    $aliasBase = Join-Path $env:TEMP 'OpenFOAM-native-paths'
    if ($aliasBase -match '\s') {
        throw 'OpenFOAM needs a TEMP directory without spaces to create path aliases.'
    }
    New-Item -ItemType Directory -Path $aliasBase -Force | Out-Null
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($resolved.ToLowerInvariant()))).Replace('-', '') }
    finally { $sha.Dispose() }
    $alias = Join-Path $aliasBase $hash.Substring(0, 24)
    if (-not (Test-Path -LiteralPath $alias)) {
        New-Item -ItemType Junction -Path $alias -Target $resolved | Out-Null
    }
    $item = Get-Item -LiteralPath $alias
    if ($item.LinkType -ne 'Junction' -or [IO.Path]::GetFullPath([string]$item.Target).TrimEnd('\') -ine $resolved.TrimEnd('\')) {
        throw "Unexpected path alias target: $alias"
    }
    return $alias.Replace('\', '/')
}
$foamRoot = ConvertTo-OpenFOAMPath $foamRoot
# Normalize environment paths for the native Windows file layer.
$foamRoot = $foamRoot.Replace('\', '/')
$platform = "$foamRoot/platforms/linuxmingw-w64GccDPInt32Opt"
$env:WM_PROJECT = 'OpenFOAM'
$env:WM_PROJECT_VERSION = '14'
$env:WM_PROJECT_DIR = $foamRoot
$env:WM_OPTIONS = 'linuxmingw-w64GccDPInt32Opt'
$env:FOAM_ETC = "$foamRoot/etc"
$env:FOAM_APPBIN = "$platform/bin"
$env:FOAM_LIBBIN = "$platform/lib"
$env:FOAM_TUTORIALS = "$foamRoot/tutorials"
$env:FOAM_RUN = (Join-Path $env:USERPROFILE 'OpenFOAM/run').Replace('\', '/')
$mpiBufferSize = 0L
if (-not [long]::TryParse($env:MPI_BUFFER_SIZE, [ref]$mpiBufferSize) -or $mpiBufferSize -lt 20000000) {
    $env:MPI_BUFFER_SIZE = '20000000'
}
function global:Get-FoamWinMpiRuntime {
    foreach ($candidate in @($env:MSMPI_BIN, "$env:ProgramFiles/Microsoft MPI/Bin")) {
        if ($candidate -and (Test-Path -LiteralPath (Join-Path $candidate 'mpiexec.exe'))) {
            return (Resolve-Path -LiteralPath $candidate).Path
        }
    }
    return $null
}
$mpiRuntime = Get-FoamWinMpiRuntime
$mpiBackend = Test-Path -LiteralPath "$platform/lib/msmpi/libPstream.dll"
if ($mpiBackend -and -not $mpiRuntime -and -not $Quiet) {
    Write-Host 'Microsoft MPI is required for multi-core meshing and solving.'
    $choice = Read-Host 'Open the Microsoft MPI installation instructions now? [y/N]'
    if ($choice -match '^(y|yes)$') {
        Start-Process 'https://www.microsoft.com/en-us/download/details.aspx?id=105289'
    }
    Write-Host 'Install msmpisetup.exe and reopen FoamWin to enable parallel mode. Serial mode remains available.'
}
if ($Parallel -and (-not $mpiRuntime -or -not $mpiBackend)) {
    throw 'Parallel mode requires the MPI-enabled FoamWin build and Microsoft MPI. Install msmpisetup.exe from the Microsoft download page, then reopen the shell.'
}
if ($mpiRuntime -and $mpiBackend) {
    $env:FOAM_MPI = 'msmpi'
    $env:WM_MPLIB = 'MSMPI'
    $env:FOAM_MPIEXEC = Join-Path $mpiRuntime 'mpiexec.exe'
    # bin/msmpi holds tools built against MS-MPI (coupledSimpleFoam's PETSc backend); they
    # shadow the serial builds in bin only while Microsoft MPI is present.
    $env:PATH = "$platform/bin/msmpi;$platform/bin;$platform/lib;$platform/lib/msmpi;$platform/lib/dummy;$mpiRuntime;$env:PATH"
} else {
    $env:FOAM_MPI = 'dummy'
    $env:WM_MPLIB = 'dummy'
    $env:FOAM_MPIEXEC = ''
    $env:PATH = "$platform/bin;$platform/lib;$platform/lib/dummy;$env:PATH"
}
# NVIDIA GPU parts (bin/amgx): coupledSimpleFoam's AmgX build and libamgxSolvers.dll. AmgX loads the
# CUDA 12 runtime: cuBLAS, cuSPARSE, cuSOLVER (and nvJitLink, cudart). Get-FoamWinCudaBin finds them in
# FOAMWIN_CUDA_BIN (one or more folders separated by ';', e.g. the bin folders of the nvidia-*-cu12 pip
# wheels, which need no administrator), then CUDA_PATH (the toolkit's folder or its bin). It returns
# every folder that holds CUDA DLLs, joined by ';', once cuBLAS, cuSPARSE and cuSOLVER have all been
# found; otherwise nothing.
function global:Get-FoamWinCudaBin {
    $required = @('cublas64_12.dll', 'cusparse64_12.dll', 'cusolver64_11.dll')
    $candidates = @()
    if ($env:FOAMWIN_CUDA_BIN) { $candidates += @($env:FOAMWIN_CUDA_BIN -split ';' | Where-Object { $_.Trim() }) }
    if ($env:CUDA_PATH) { $candidates += @("$env:CUDA_PATH/bin", $env:CUDA_PATH) }
    $folders = @()
    $found = @{}
    foreach ($candidate in $candidates) {
        $candidate = $candidate.Trim()
        if (-not (Test-Path -LiteralPath $candidate -PathType Container)) { continue }
        $dlls = @(Get-ChildItem -LiteralPath $candidate -Filter '*.dll' -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^(cublas|cublasLt|cusparse|cusolver|nvJitLink|cudart)64_' -or $_.Name -match '^nvJitLink_' })
        if (-not $dlls.Count) { continue }
        $full = (Resolve-Path -LiteralPath $candidate).Path
        if ($folders -notcontains $full) { $folders += $full }
        foreach ($dll in $dlls) { $found[$dll.Name.ToLowerInvariant()] = $true }
    }
    foreach ($name in $required) { if (-not $found[$name]) { return $null } }
    return ($folders -join ';')
}
# bin/amgx and the CUDA folders go last on PATH, after the CPU tools, so bin/coupledSimpleFoam.exe stays
# the one run as coupledSimpleFoam while `libs ("libamgxSolvers.so")` and the AmgX build can load.
$foamWinCudaBin = Get-FoamWinCudaBin
if ($foamWinCudaBin -and (Test-Path -LiteralPath "$platform/bin/amgx")) {
    $env:PATH = "$env:PATH;$platform/bin/amgx;$foamWinCudaBin"
}
# Standalone mesher; keep its runtime separate from OpenFOAM DLLs.
$gmshDirectory = Join-Path $PSScriptRoot 'gmsh'
if (Test-Path -LiteralPath (Join-Path $gmshDirectory 'gmsh.exe')) {
    $env:PATH = "$gmshDirectory;$env:PATH"
}
# coupledSimpleFoam's NVIDIA GPU build (AmgX) is bin/amgx/coupledSimpleFoam.exe. It is not put first on
# PATH, where it would shadow the CPU build: run it as coupledSimpleFoamAmgX.
function global:coupledSimpleFoamAmgX {
    $gpuBin = "$env:FOAM_APPBIN/amgx"
    if (-not (Test-Path -LiteralPath "$gpuBin/coupledSimpleFoam.exe")) { throw 'This FoamWin has no GPU build (bin/amgx).' }
    $cudaBin = Get-FoamWinCudaBin
    if (-not $cudaBin) { throw 'The GPU solver needs the CUDA 12 runtime (cuBLAS, cuSPARSE, cuSOLVER): install the NVIDIA CUDA Toolkit 12, or set FOAMWIN_CUDA_BIN to the folder(s) holding those DLLs (for example the bin folders of the nvidia-cublas-cu12, nvidia-cusparse-cu12, nvidia-cusolver-cu12, nvidia-nvjitlink-cu12 pip wheels), and reopen the shell.' }
    $saved = $env:PATH
    try {
        $env:PATH = "$gpuBin;$cudaBin;$saved"
        & "$gpuBin/coupledSimpleFoam.exe" @args
    } finally { $env:PATH = $saved }
}
# gpuSimpleFoam (bin/amgx/gpuSimpleFoam.exe with gpuSimple.dll): steady incompressible SIMPLE, laminar or
# kEpsilon, with the whole outer iteration on the GPU. It runs in a foamRun case in place of foamRun.
function global:gpuSimpleFoam {
    $gpuBin = "$env:FOAM_APPBIN/amgx"
    if (-not (Test-Path -LiteralPath "$gpuBin/gpuSimpleFoam.exe")) { throw 'This FoamWin has no gpuSimpleFoam (bin/amgx).' }
    $cudaBin = Get-FoamWinCudaBin
    if (-not $cudaBin) { throw 'gpuSimpleFoam needs the CUDA 12 runtime (cuBLAS, cuSPARSE, cuSOLVER): install the NVIDIA CUDA Toolkit 12, or set FOAMWIN_CUDA_BIN to the folder(s) holding those DLLs, and reopen the shell.' }
    $saved = $env:PATH
    try {
        $env:PATH = "$gpuBin;$cudaBin;$saved"
        & "$gpuBin/gpuSimpleFoam.exe" @args
    } finally { $env:PATH = $saved }
}
# gpuPimpleFoam (bin/amgx/gpuPimpleFoam.exe, the same gpuSimple.dll): transient incompressible PISO
# (Euler or backward, laminar or RAS) with every time step on the GPU, in place of foamRun.
function global:gpuPimpleFoam {
    $gpuBin = "$env:FOAM_APPBIN/amgx"
    if (-not (Test-Path -LiteralPath "$gpuBin/gpuPimpleFoam.exe")) { throw 'This FoamWin has no gpuPimpleFoam (bin/amgx).' }
    $cudaBin = Get-FoamWinCudaBin
    if (-not $cudaBin) { throw 'gpuPimpleFoam needs the CUDA 12 runtime (cuBLAS, cuSPARSE, cuSOLVER): install the NVIDIA CUDA Toolkit 12, or set FOAMWIN_CUDA_BIN to the folder(s) holding those DLLs, and reopen the shell.' }
    $saved = $env:PATH
    try {
        $env:PATH = "$gpuBin;$cudaBin;$saved"
        & "$gpuBin/gpuPimpleFoam.exe" @args
    } finally { $env:PATH = $saved }
}
# checkMesh typed as it is, or with -case only, is stokesmesh's mesh check: the same checks and the same report, and
# after them what a flow solver looks at, on all cores, in seconds where OpenFOAM's own takes up to hours on large meshes. OpenFOAM's program runs with any other
# option, when it is typed as checkMesh.exe, and for a mesh stokesmesh cannot read, such as a decomposed one.
function global:checkMesh {
    # What the first program says of a mesh it cannot read must not end a strict script before the second is tried
    $ErrorActionPreference = 'Continue'
    $case = '.'
    $plain = $true
    for ($i = 0; $i -lt $args.Count; $i++) {
        if ($args[$i] -eq '-case' -and $i + 1 -lt $args.Count) { $i++; $case = [string]$args[$i] } else { $plain = $false }
    }
    if ($plain -and (Test-Path -LiteralPath "$env:FOAM_APPBIN/stokesmesh.exe")) {
        & "$env:FOAM_APPBIN/stokesmesh.exe" check $case
        if ($LASTEXITCODE -eq 0) {
            Write-Host "Checked by stokesmesh on all cores. OpenFOAM's own check: checkMesh.exe"
            return
        }
        Write-Host "Trying OpenFOAM's own check instead."
    }
    & "$env:FOAM_APPBIN/checkMesh.exe" @args
}
function global:Invoke-FoamWinParallel {
    param(
        [Parameter(Mandatory=$true)][ValidateRange(2,256)][int]$Processes,
        [Parameter(Mandatory=$true)][string]$Application,
        [string]$Case = (Get-Location).Path,
        [string[]]$Arguments = @()
    )
    if ($env:FOAM_MPI -ne 'msmpi' -or -not $env:FOAM_MPIEXEC) {
        throw 'Microsoft MPI is unavailable. Install it and reopen the FoamWin shell.'
    }
    $exe = Join-Path $env:FOAM_APPBIN (($Application -replace '\.exe$','') + '.exe')
    if (-not (Test-Path -LiteralPath $exe)) { throw "Application not found: $Application" }
    $nativeCase = ConvertTo-OpenFOAMPath $Case
    & $env:FOAM_MPIEXEC -n $Processes $exe -parallel -case $nativeCase @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Application failed with MPI exit code $LASTEXITCODE" }
}
if (-not $Quiet) {
    New-Item -ItemType Directory -Path $env:FOAM_RUN -Force | Out-Null
    Set-Location (ConvertTo-OpenFOAMPath $env:FOAM_RUN)
    Write-Host 'OpenFOAM 14 native Windows environment loaded.'
    Write-Host 'Try: blockMesh -help'
    Write-Host "Parallel backend: $env:FOAM_MPI"
    if ($env:FOAM_MPI -eq 'msmpi') { Write-Host 'Example: Invoke-FoamWinParallel -Processes 4 -Application icoFoam -Case <case-folder>' }
    Write-Host "Run the cavity test: & '$PSScriptRoot/of14-smoke-test.ps1'"
}
