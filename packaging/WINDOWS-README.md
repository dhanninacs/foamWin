# FoamWin — OpenFOAM 14 for Windows

64-bit Windows executables, double precision, 32-bit labels, serial or local
parallel execution with Microsoft MPI.
The PowerShell launcher runs without MSYS2 or WSL. Building from source still
requires a Linux MinGW-w64 cross compiler.

## Run the portable package

Extract the ZIP, then double-click `of14-shell.bat`.
Installation directories with spaces work through a temporary junction alias.
The launcher leaves the installation in its original location. For your own case
folder with spaces, pass `-case (ConvertTo-OpenFOAMPath 'D:/my case')` after loading
the launcher. The smoke-test script handles this automatically.

Alternatively, from PowerShell:

```powershell
. ./of14-shell.ps1
blockMesh -help
& ./of14-smoke-test.ps1
```

If Windows blocks script execution, start with:

```powershell
powershell.exe -ExecutionPolicy Bypass -File ./of14-smoke-test.ps1
```

The smoke test copies the included legacy icoFoam cavity tutorial into a new
folder under `%USERPROFILE%/OpenFOAM/run`, runs blockMesh, checkMesh and icoFoam,
and verifies the final velocity field at time 0.5. Logs stay in that case folder.
Open `cavity.foam` in a separately installed ParaView to view the result.

## Install

Use `OF14-win-setup.exe`, or:

```powershell
powershell.exe -ExecutionPolicy Bypass -File ./setup-openfoam14.ps1
```

The script defaults to `%LOCALAPPDATA%/OpenFOAM-14-win`; `-InstallDir` changes it
and `-NoShortcut` disables the desktop shortcut. The GUI installer offers MSYS2
as an optional component; it is not needed by the native launcher.

## Validation on 31 October 2026

All 176 executables passed `-help` on Windows, and import checks cover them
with both MPI backends. The cavity case passed blockMesh, checkMesh (Mesh OK),
and icoFoam through time 0.5, serially and on four MPI processes. Scotch and
METIS decomposed it into four parts, and PT-Scotch and Zoltan redistributed it
on four MPI processes. cfMesh's cartesianMesh, tetMesh and pMesh meshed the
included cube and passed checkMesh. These are smoke tests, not validation of
every solver, mesher or physical model.

The package includes the GCC 13 Win32 runtimes used for this validation. The
stack-trace helper is linked into libOpenFOAM.dll. The legacy particle library is named liblagrangOld.dll to
avoid Windows' case-insensitive collision with modern libLagrangian.dll.
OpenFOAM constructor initialization order is corrected for MinGW.

No bundled ParaView. Runtime code compilation needs additional
compiler setup. See the source repository for GPLv3 source and porting notes.


## Parallel meshing and solving

Microsoft MPI is optional for serial work and required for parallel runs. Install
`msmpisetup.exe` from [Microsoft MPI](https://www.microsoft.com/en-us/download/details.aspx?id=105289),
then reopen FoamWin. If the runtime is missing, the interactive launcher prompts
to open that page and retains serial mode. The SDK is only needed when building.

From the extracted package directory, run these validated examples:

```powershell
. ./of14-shell.ps1 -Quiet -Parallel
./of14-smoke-test.ps1 -Processes 4
./of14-mesh-test.ps1 -Processes 4
```

For your own case, set `numberOfSubdomains` in `system/decomposeParDict` to match
`-Processes`, select a `method`, then run `decomposePar`.
Use `Invoke-FoamWinParallel -Processes 4 -Application icoFoam -Case <case-folder>`
(or your solver). Run `reconstructPar -latestTime` afterwards.
`snappyHexMesh` supports the same helper; `blockMesh` remains serial.
The mesh example includes parallel refinement, mesh reconstruction, and quality checks.
Local runs on two and four processes have been validated; multi-host operation and
performance scaling have not been tested.

Besides `simple`, `hierarchical`, `manual` and `random`, the `scotch` and `metis`
graph partitioners work with `decomposePar`, and `ptscotch` and `zoltan` work for
parallel redistribution (`redistributePar`) and load balancing under Microsoft MPI.
Their license texts are in `runtime-licenses`.

## StokesMesh (cfMesh)

cfMesh's meshers are included: `cartesianMesh`, `tetMesh`, `pMesh`, `cartesian2DMesh`,
`generateBoundaryLayers`, `improveMeshQuality` and its surface utilities. Run
`./of14-cfmesh-test.ps1` to mesh the included cube (`examples/cfMeshBox`) with two
boundary layers and check the result. STL patches without a type are read as
`empty`; set their type with a `renameBoundary` entry in `meshDict`, as the example
does. They are built from StokesMesh (https://github.com/dhanninacs/StokesMesh), an
open-source fork of cfMesh for OpenFOAM 14, which also adds `stokesmesh`, a tool for
structured and swept meshes and for finished ones, and to fill a volume from its surface
mesh: `stokesmesh --help`. `stokesmesh surface-details` and `surface-clean` get a dirty STL
ready, and `stokesmesh advise` says what is wrong with a mesh and where.

Typed in the FoamWin shell without options, `checkMesh` runs `stokesmesh check`: the same
checks and report on all cores, in seconds on large meshes. `checkMesh.exe`, or any option
but `-case`, runs OpenFOAM's own. The fast one also makes the checks a flow solver makes, so
a mesh that `checkMesh.exe` passes can fail there.

## coupledSimpleFoam

`coupledSimpleFoam` is included: a steady incompressible solver that solves
velocity and pressure as one coupled system, run in a case directory with a
`COUPLED` dictionary in `system/fvSolution`. `bin/coupledSimpleFoam.exe` is the serial
build (Eigen backend) and needs no MPI. With Microsoft MPI installed, the shell uses
`bin/msmpi/coupledSimpleFoam.exe` instead: the PETSc backend, which runs in parallel
(`mpiexec -n 6 coupledSimpleFoam -parallel` after `decomposePar`, with
`linearSolver PETSc;` in `COUPLED`) and on one core. It is built from
the open-source coupledSimpleFoam repository (GPL-3.0); see the source repository.

### On an NVIDIA GPU

`bin/amgx/coupledSimpleFoam.exe` is the same solver on one NVIDIA GPU, through
NVIDIA AmgX (`amgxsh.dll`, BSD-3-Clause; licenses in `runtime-licenses/amgx`). Run it
from the shell as `coupledSimpleFoamAmgX` (add `-region fluid` for a conjugate case)
with `linearSolver AmgX;` in `COUPLED`. It needs a GPU of compute capability 7.5, 8.x,
8.9 or 12.0 and the CUDA Toolkit 12, which the shell finds through `CUDA_PATH`.

### gpuSimpleFoam

`bin/amgx/gpuSimpleFoam.exe` is OpenFOAM's steady SIMPLE solver (`foamRun -solver
incompressibleFluid`: laminar or `kEpsilon` with wall functions, `porosityForce`,
`inletOutlet`, `symmetry`) with the whole outer iteration on the GPU. Run it from the
shell as `gpuSimpleFoam` in a `foamRun` case. It has the same GPU and CUDA 12
requirements as the coupled GPU build, and it is built from the open-source gpuSimpleFoam
repository (GPL-3.0). It solves the pressure with its own multigrid solver, gpuAMG;
`gpuAMG no;` in the `p` solver dictionary selects AmgX.

### gpuPimpleFoam

`bin/amgx/gpuPimpleFoam.exe` is the same front end and `gpuSimple.dll` for transient cases:
OpenFOAM's `incompressibleFluid` with one outer corrector (PISO), `Euler` or `backward`, a fixed
or `maxCo`-controlled time step, laminar or the RAS models gpuSimpleFoam has, boundary values
that change with time, and restarts. Run it from the shell as `gpuPimpleFoam` in a `foamRun`
case; it stops and names anything else it does not support.

## Agent skills

The source repository's `skills` folder has Agent Skills for AI coding agents: running
the CPU solvers, the coupled solver and the GPU solver on FoamWin.

## Attaching a CFD application

The native engine includes surfaceFeatures, foamPostProcess and foamToVTK,
plus the existing meshing, solver and parallel tools. `of14-env.ps1` returns a
JSON environment and tool inventory for a Windows host adapter; no Bash is needed.
Run `./of14-runtime-test.ps1` to validate feature extraction, modern solving,
velocity post-processing and VTK export. See the source repository's
[attachment guide](https://github.com/dhanninacs/foamWin/blob/main/docs/NATIVE-ENGINE.md)
for the interface and Windows runner requirements. The GUI application and CAD/VTK
Python dependencies are separate from this engine.
