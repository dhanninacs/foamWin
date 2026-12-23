# Build gpuSimpleFoam's CUDA library (gpuSimple.dll and its import library gpuSimple.lib)
# natively on Windows, for the GPU segregated solver (scripts/build-gpusimple.sh,
# GPUSIMPLE_WINDOWS_BUILD).
#
# gpuSimple.cu is CUDA C++ and builds only with nvcc + MSVC, so this runs on Windows, not in
# the MinGW cross-build; gpuSimpleFoam.exe calls it through its plain C API (gpuSimple.h),
# which MinGW code can link, the same way it links AmgX.
#
#   scripts\build-gpusimple.ps1 -Source <gpuSimpleFoam clone> -AmgX <build-amgx.ps1 Release folder>
#                               -AmgXInclude <AmgX 2.5.0 source include folder> -Build <new folder>
#                               [-Cuda <toolkit>] [-Architectures "75 80 86 89 120"]
#
# Needs: Visual Studio 2022 Build Tools (C++), the CUDA Toolkit 12.x, and scripts/build-amgx.ps1's
# output. The source is https://github.com/dhanninacs/gpuSimpleFoam at the commit that
# scripts/build-gpusimple.sh names (GPUSIMPLE_COMMIT); this script does not download anything.
param(
    [Parameter(Mandatory = $true)][string]$Source,
    [Parameter(Mandatory = $true)][string]$AmgX,
    [Parameter(Mandatory = $true)][string]$AmgXInclude,
    [Parameter(Mandatory = $true)][string]$Build,
    [string]$Cuda = $env:CUDA_PATH,
    [string]$Architectures = '75 80 86 89 120'
)
$ErrorActionPreference = 'Stop'
$src = Join-Path (Resolve-Path -LiteralPath $Source).Path 'src\gpuSimpleFoam'
foreach ($f in 'gpuSimple.cu', 'gpuSimple.h') {
    if (-not (Test-Path -LiteralPath (Join-Path $src $f))) { throw "Missing $src\$f" }
}
if (-not (Test-Path -LiteralPath (Join-Path $AmgX 'amgxsh.lib'))) { throw "Missing $AmgX\amgxsh.lib" }
if (-not (Test-Path -LiteralPath (Join-Path $AmgXInclude 'amgx_c.h'))) { throw "Missing $AmgXInclude\amgx_c.h" }
if (-not $Cuda) { throw 'Set -Cuda or CUDA_PATH to the CUDA Toolkit folder' }
if ((Split-Path -Leaf $Cuda) -ieq 'bin') { $Cuda = Split-Path -Parent $Cuda }
$nvcc = Join-Path $Cuda 'bin\nvcc.exe'
if (-not (Test-Path -LiteralPath $nvcc)) { throw "nvcc.exe not found under $Cuda\bin" }
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vs) { throw 'Visual Studio 2022 C++ build tools not found' }
$vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
if (Test-Path -LiteralPath $Build) { throw "Build folder already exists: $Build" }
New-Item -ItemType Directory -Path $Build | Out-Null
$Build = (Resolve-Path -LiteralPath $Build).Path
Copy-Item -LiteralPath (Join-Path $src 'gpuSimple.cu'), (Join-Path $src 'gpuSimple.h') -Destination $Build
# the headers gpuSimple.cu includes: gsAmg.cuh (the gpuAMG pressure solver, from gpuSimpleFoam
# 2d0a2c8) and gsBlockAmg.cuh (the coupled mode's block AMG, later); any that the pinned source has
Get-ChildItem -LiteralPath $src -Filter '*.cuh' | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $Build }
$AmgX = (Resolve-Path -LiteralPath $AmgX).Path
$AmgXInclude = (Resolve-Path -LiteralPath $AmgXInclude).Path
$gencode = ($Architectures -split '\s+' | Where-Object { $_ } |
    ForEach-Object { "-gencode arch=compute_$_,code=sm_$_" }) -join ' '
# /MD: the same MSVC C++ runtime (msvcp140.dll) that amgxsh.dll uses and bin/amgx ships;
# the CUDA runtime is linked statically, so only amgxsh.dll and the user's CUDA 12 libraries
# are needed at run time.
# /EHs /EHc-: gpuSimple.dll's extern "C" functions throw and catch inside themselves; without
# them MSVC may assume that such functions never throw.
# vcvars64.bat looks for vswhere.exe on PATH and says so on stderr when it is not there; it still
# sets the environment, so its output is discarded.
$cmd = "`"$vcvars`" > nul 2>&1 && cd /d `"$Build`" && `"$nvcc`" -O3 -std=c++14 $gencode " +
    "-DGS_BUILD_DLL -Xcompiler /EHs,/EHc- -Xcompiler /MD -Xlinker /NODEFAULTLIB:LIBCMT -shared -I`"$AmgXInclude`" gpuSimple.cu " +
    "`"$AmgX\amgxsh.lib`" -o gpuSimple.dll"
cmd /c "$cmd > `"$Build\build.log`" 2>&1"
if ($LASTEXITCODE -ne 0) { Get-Content "$Build\build.log" -Tail 40; throw 'gpuSimple build failed' }
foreach ($name in 'gpuSimple.dll', 'gpuSimple.lib') {
    if (-not (Test-Path -LiteralPath "$Build\$name")) { throw "Missing $Build\$name" }
}
Write-Host "Built $Build\gpuSimple.dll for CUDA architectures $Architectures"
Write-Host "Set GPUSIMPLE_WINDOWS_BUILD to $Build for scripts/build-gpusimple.sh"
