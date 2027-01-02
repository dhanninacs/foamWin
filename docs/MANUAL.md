# FoamWin manual

Installing, parallel runs, meshing, the coupled and GPU solvers, building from source, and attaching an
application. The short version is the [README](../README.md); downloads and timings are at
<https://stokescfd.com/foamwin/>.

**FoamWin** (`foamwin`) is a community Windows port of Foundation OpenFOAM 14,
using MinGW-w64 and the blueCFD-derived Windows OS layer. It includes a native
PowerShell launcher, a Windows installer, and validated cavity examples.

This is an independent community port, not an official OpenFOAM distribution.
The Windows binaries run without MSYS2 or WSL. Building from source requires Linux.

**Project site:** <https://dhanninacs.github.io/foamWin/> — downloads, what ships,
validation details, limitations and the application attachment guide.

## Download and install

The latest release is **v14.0.0-win.30**: `startFields` gives steady runs a better start, `fill` makes its tetrahedra itself where Gmsh fails, `--walls-except` names the few solids without layers, and layers in narrow slots no longer leave points bare. v14.0.0-win.29: the mesh check rates cells as Fluent does (win.28 rated some too high), polyhedra have fewer poor cells and take longer to fill, and layers on rough parts pass the skewness check. v14.0.0-win.28: `checkMesh` in the shell also makes the checks a flow solver makes, polyhedra are built to pass them, and `stokesmesh export --fluent` keeps every body and boundary by its name. v14.0.0-win.27: polyhedra with boundary layers come out sound at sharp edges, and every mesher ends with how the mesh stands against what flow solvers ask for. v14.0.0-win.26: blade passages get matching periodic sides (`--same-sides`), pipe tees are meshed in hexahedra (`stokesmesh blocks`), and `cartesianMesh` runs on any number of MPI processes. v14.0.0-win.25: every cell of a finished mesh can be split into eight, piece by piece for very large meshes (`stokesmesh multiply`). v14.0.0-win.24: a body meshed by itself can be put into another mesh (`stokesmesh insert`), and large open flows take fewer cells (`stokesmesh fill --square`). v14.0.0-win.23: the meshers come from StokesMesh, our fork of cfMesh, with a surface mesh first and the volume filled from it, exact first layers, a cleaner for dirty surfaces, and a `checkMesh` that takes seconds. v14.0.0-win.22: `gpuSimpleFoam` and `gpuPimpleFoam` take `totalPressure` on `p`, solve the pressure with gpuAMG by default and hand it over from AmgX where that fails, and steady GPU runs are about 5% faster. v14.0.0-win.21: `gpuPimpleFoam` runs transient incompressible cases (PISO, laminar or RAS, `Euler` or `backward`) with every time step on the GPU. v14.0.0-win.20: coupledSimpleFoam runs transient cases with several fluid regions, and `gpuSimpleFoam` copies fields back from the GPU only when a function object reads them and stops a coupled run when one asks. v14.0.0-win.19: coupledSimpleFoam runs `foamMultiRun` cases with several fluid regions on one rank with its PETSc build (win.18 stopped in the second fluid). v14.0.0-win.18: coupledSimpleFoam runs `foamMultiRun` cases unchanged (several fluid and solid regions, also under `-parallel`), picks its settings from the case, has a CPU block AMG and a transient mode with turbulence, energy and conjugate heat transfer; `gpuSimpleFoam` runs coupledSimpleFoam cases, conjugate heat transfer included, with the whole coupled iteration on the GPU. v14.0.0-win.17: gpuAMG, FoamWin's own GPU pressure solver (single-precision multigrid inside a double-precision CG), is an opt-in for `gpuSimpleFoam` (`gpuAMG yes;`) and an OpenFOAM linear solver for any solver (`libs ("libgpuAMGSolvers.so"); solver gpuAMG;`), serial or `-parallel`. v14.0.0-win.16: `solver AmgX;` runs under `-parallel` (the ranks gather the matrix to one GPU), coupledSimpleFoamAmgX no longer stalls or diverges with its default smoother, `gpuSimpleFoam` documents what it supports and honours `pRefPoint`, and `scripts/check-gpu.ps1` and `scripts/bench-gpu.ps1` check and time the GPU solvers. v14.0.0-win.15: `gpuSimpleFoam` runs `controlDict` function objects on current fields and records its GPU residuals in the `residuals` function object. v14.0.0-win.14: `gpuSimpleFoam` runs stock Eddy3D wind cases (atmospheric-boundary-layer inlet and rough-ground walls, Spalding, `realizableKE`, `slip`, several porous zones, `limitMag`), and coupledSimpleFoam gains controlDict function objects and a first-order transient mode. v14.0.0-win.13 added `gpuSimpleFoam`, OpenFOAM's steady SIMPLE solver (laminar or `kEpsilon`, porous zones) with the whole outer iteration on an NVIDIA GPU, 5× `foamRun` on 10 cores on an outdoor wind case. v14.0.0-win.12: coupledSimpleFoam's GPU build adds `relTolReduction` (each AmgX solve cuts its own residual by a set factor) and a faster host-side assembly, and its documentation gives the settings for outdoor wind cases (`pseudoCo 5`). v14.0.0-win.11: coupledSimpleFoam applies `constant/fvModels` and `system/fvConstraints` (porous zones and other momentum sources) on all three builds, and its conjugate temperature assembly is faster with the same answers. v14.0.0-win.10 made Gauss-Seidel the default AmgX smoother, took the CUDA 12 runtime from pip wheels without administrator rights (`FOAMWIN_CUDA_BIN`) and added `of14-env.ps1 -Gpu`. v14.0.0-win.9 added NVIDIA AmgX for any solver's equations (`libs ("libamgxSolvers.so"); solver AmgX;`), so transient `foamRun` runs can solve their pressure on the GPU, through adaptive mesh refinement too. v14.0.0-win.8 made:
  - the GPU solver run on Windows Server over Remote Desktop, as every executable is now Terminal-Server aware;
  - conjugate heat transfer run on the CPU builds too, including periodic (cyclic) cells;
  - the CPU coupled solver's BiCGSTAB backend about 10× faster.

win.7 added coupledSimpleFoam on an NVIDIA GPU (AmgX) for flow, heat transfer and conjugate heat transfer. On the cases measured it is 3–4× faster than the coupled solver on 10 CPU cores and 14–23× faster than OpenFOAM's own solvers.
Earlier releases remain available on the releases page.
Its distribution files retain the tested OpenFOAM package names:

| File | Purpose |
|---|---|
| `OF14-win-setup.exe` | Guided installer, Desktop/Start Menu shortcuts, and uninstaller |
| `OF14-win.zip` | Portable distribution with a PowerShell installation option |

Download these assets from [GitHub Releases](https://github.com/dhanninacs/foamWin/releases/latest).
The source archive alone does not contain the compiled Windows binaries.

For the installer, run `OF14-win-setup.exe` and approve the Windows administrator
prompt. For the portable package, extract the ZIP into a folder of your choice.
Open the **OpenFOAM 14** shortcut or double-click `of14-shell.bat`.

The shell configures the binaries and DLLs and opens your OpenFOAM run directory.
Installation paths containing spaces are supported through junction aliases.
MSYS2 is optional and is not required by the native launcher.

## Run the cavity example

In the OpenFOAM shell:

```powershell
blockMesh -help
```

Then run the complete smoke-test command printed by the launcher. It points to
`of14-smoke-test.ps1` in the installation directory. The script:

1. Copies the included legacy icoFoam cavity tutorial into a new run folder.
2. Runs `blockMesh`, `checkMesh`, and `icoFoam`.
3. Checks for `Mesh OK` and the final velocity field at time **0.5 s**.
4. Retains the logs and creates `cavity.foam` for post-processing.

If you are already in the extracted distribution directory, you can run it directly:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ./of14-smoke-test.ps1
```

Install ParaView separately and open `cavity.foam` to inspect the result.
See [Windows usage](../packaging/WINDOWS-README.md) for installation and path details.

## Validation

Native Windows testing covered:

- Startup checks for **all packaged executables**.
- The legacy cavity example: mesh generation, `Mesh OK`, and icoFoam through 0.5 s.
- Scotch and METIS decomposition, PT-Scotch and Zoltan parallel redistribution.
- cfMesh `cartesianMesh` with boundary layers, passing `checkMesh`.
- The modern incompressibleFluid cavity with `foamRun` through time 10.
- Actual installation, installed-package execution, and the Desktop shortcut.
- Installation/case paths with spaces, runtime DLL imports, and ZIP integrity.
- `scripts/test-windows-fixes.ps1 -RuntimeRoot <install> -OutputDirectory <new-folder>`:
  `decomposePar` and `reconstructPar` without `-libs` on a wall-function case, `-libs` and
  `FOAM_LIBS` with bare words (also through `mpiexec`), and Ctrl+Break with
  `stopAtWriteNowSignal 21` writing the current time and ending the run.
- `scripts/check-gpu.ps1 -RuntimeRoot <install> -OutputDirectory <new-folder>`: the GPU solvers
  against CPU OpenFOAM, cell by cell, on small cases in `scripts/check-gpu/cases`. See
  [GPU regression checks](#gpu-regression-checks).

These are execution and smoke tests, not exhaustive physical-model benchmarks.

### GPU regression checks

`scripts/check-gpu.ps1` runs each GPU solver and a CPU reference on the same case and compares the
written fields cell by cell: the largest difference, relative to the largest reference value, must
be within the check's tolerance. Each check also runs a **control**, the solver under test with one
physical property raised by 1%, which must fail; a control that passes means the check can no
longer fail, and the suite fails. Tolerances come from measurement and are recorded in the script.

| Check | Reference | Under test |
| --- | --- | --- |
| gpuSimpleFoam, laminar | `foamRun`, 100 SIMPLE iterations | `gpuSimpleFoam` |
| gpuSimpleFoam, kEpsilon with wall functions | `foamRun`, 30 iterations | `gpuSimpleFoam` |
| coupledSimpleFoam, converged (rms, with `rhieChowFactor` set to SIMPLE's U relaxation; see coupledSimpleFoam's USAGE 8.3) | `foamRun` converged to 1e-10 | `coupledSimpleFoam` (SparseLU) |
| coupledSimpleFoam on the GPU | `coupledSimpleFoam` (SparseLU) | `coupledSimpleFoamAmgX` |
| Conjugate heat transfer, cyclic | `coupledSimpleFoam -region fluid` (SparseLU, Eigen) | the AmgX build, coupled and conjugate systems on the GPU |
| `solver AmgX;`, transient | `foamRun`, GAMG | `foamRun`, `solver AmgX;` for p |
| `solver AmgX;`, 2 MS-MPI ranks | `foamRun -parallel`, GAMG | the same with AmgX, same decomposition |

GPU checks report SKIP without the CUDA runtime; `-SkipParallel` skips the MS-MPI check. Run it
before each release; the release notes say which checks ran.

### GPU benchmarks

`scripts/bench-gpu.ps1 -RuntimeRoot <install> -OutputDirectory <new-folder>` times the GPU solvers
against `foamRun` on several MS-MPI ranks, on the same public cases scaled from 33k to 1M cells
(`-Sizes` sets the ladder, `-Cores` the ranks). It reports the wall-clock time per step, from runs
of 10 and 10 + n steps so start-up and the first AmgX setup cancel out, the wall time to converge
for the steady cavity, and the size from which each GPU solver is faster, in `results.md` with the
hardware: attach that file to an issue to share your GPU's numbers.

On an RTX 4000 Ada (slow double precision) against an i9-13900 on 10 ranks, with the v14.0.0-win.16
release ([full results](benchmarks/win16-rtx4000ada.md)):

| Case | 33k cells | 262k cells | 1M cells |
| --- | ---: | ---: | ---: |
| gpuSimpleFoam, time to converge (steady cavity) | 1.6× | 4.1× | 12.6× |
| coupledSimpleFoamAmgX, time to converge (steady cavity) | 0.7× | 1.0× | 11.6× |
| gpuSimpleFoam, time per step (kEpsilon duct; 20k / 164k / 625k cells) | 4.1× | 10.7× | 23.4× |
| `solver AmgX;` on 10 ranks, time per step (transient cavity) | 0.3× | 0.7× | 1.8× |

Below 1× the GPU path is slower than `foamRun` with GAMG. `solver AmgX;` sends only the linear
solve to the GPU, and on this card it pays off only from about 1M cells.

## Limitations

- Optional Microsoft MPI enables local parallel solving and snappyHexMesh; serial fallback remains available.
- **64-bit Windows**, double precision, 32-bit labels.
- ParaView is not bundled.
- Runtime code compilation needs additional compiler configuration.
- The build needs a MinGW zlib (on Ubuntu, `sudo apt install libz-mingw-w64-dev`), and the
  partitioners and cfMesh need their separately cloned sources (see below).
- `stopAtWriteNowSignal` and `writeNowSignal` are read from `configDict` at startup (the
  installed one, or `%USERPROFILE%\.OpenFOAM\14\configDict`), not from a case's `controlDict`.
  On Windows the usable signal is 21 (SIGBREAK, sent by Ctrl+Break).

Planned work on FoamWin and its GPU solvers is in [ROADMAP.md](../ROADMAP.md).

## Source and packaging

Use a **case-sensitive Linux filesystem** for the source checkout. OpenFOAM has
files and directories whose names differ only by capitalization; a normal Windows
checkout can merge or overwrite them.

Build tools include MinGW-w64 GCC, make, and flex. Packaging requires Python 3,
NSIS, and zip. With the cross-build prerequisites available:

```bash
bash OpenFOAM-14/build-all.sh
bash scripts/make-installer.sh
```

For a completed build outside this repository, set `OF14_SOURCE` to its OpenFOAM
directory. `OF14_OUTPUT` selects the output folder. `WIN_RUNTIME_DIR` and
`OF14_EXT_LIBBIN` select compiler runtimes and the stack-trace helper when needed.
Packaging validates imports and produces fresh EXE/ZIP distributions.

| Path | Contents |
|---|---|
| `OpenFOAM-14/` | Patched OpenFOAM sources and Windows build rules |
| `third-party/stack_trace/` | Windows stack-trace helper source |
| `installer/` | Native launcher, smoke test, and installer definitions |
| `scripts/` | Build/packaging helpers and validation checks |
| `packaging/` | Windows usage, packaging, and repair documentation |

See [porting notes](../PORTING-NOTES.md), [repair details](../packaging/WINDOWS-REPAIR.md),
and [packaging instructions](../packaging/README.md).

## Privacy and publishing

Before publishing source changes:

```bash
python3 scripts/check-private-data.py --history
```

This pattern-based check reports file paths and finding categories without printing
matched secrets. Credentials, compiled artifacts, and local validation output are
excluded by `.gitignore`. Keep private backups outside the repository. Attach the
EXE and ZIP to GitHub Releases rather than committing them to the source tree.
See [repository settings](../REPOSITORY.md) and [release notes](../CHANGELOG.md).

## License and credits

OpenFOAM and the derived Windows patches are distributed under **GPLv3**; see
[LICENSE](../LICENSE) and [OpenFOAM COPYING](../OpenFOAM-14/COPYING). Preserve the OpenFOAM
Foundation and blueCFD/blueCAPE upstream copyright and attribution. Third-party
runtime DLLs retain their own licenses and notices, included with the distributions.


## A better start than rest

A steady run that starts at rest spends its first iterations finding a flow that could have
been guessed, and natural convection in a closed space can blow up from there. In the
FoamWin shell, type `startFields` in the case before `foamRun` (or `startFields -case
<folder>`):

```powershell
blockMesh
startFields
foamRun -solver incompressibleFluid
```

| Case | What it does |
|---|---|
| Steady `incompressibleFluid` or `simpleFoam`, a given flow in and a given pressure out | `potentialFoam` writes the potential flow into `0/U`. Solver settings it needs and the case lacks are used for that step only. |
| Steady, laminar `fluid` in a closed space with gravity | 50 iterations of a fluid 100 times as viscous, then its fields go into `0`. |
| Anything else: a run in time, a velocity in `0/U` that is not zero, results already there, a pressure inlet | Nothing, and it says why. |

The fields from before are kept in the case's `startFields` folder; copy them back to undo it.
Use it before `decomposePar`.

| Measured, one core | From rest | After `startFields` |
|---|---|---|
| Cylinder in a channel, Re 20, 9,194 cells, to 1e-7 | 190 iterations | 144 |
| Ball in a tunnel, Re 1e5, k-omega SST: drag stays within 1 % | 220 iterations | 94 |
| Closed box, hot and cold wall, Ra 1e5, 40 x 40 cells | blows up | converges in 867 |

It is a start, not a cure: at Ra 1e7 the same box still blew up on that mesh. Starting
everywhere at the inlet's velocity was quicker round the ball, and blew up in a square duct
with a corner, so it is not what `startFields` does.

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
`-Processes`, select a `method` (see below), then run `decomposePar`.
Use `Invoke-FoamWinParallel -Processes 4 -Application icoFoam -Case <case-folder>`
(or your solver). Run `reconstructPar -latestTime` afterwards.
`snappyHexMesh` supports the same helper; `blockMesh` remains serial.
The mesh example includes parallel refinement, mesh reconstruction, and quality checks.
Local runs on two and four processes have been validated; multi-host operation and
performance scaling have not been tested.

To build the MPI additions after a serial cross-build, run
`scripts/build-msmpi.sh <extracted-msmpi-sdk-directory>` on Linux.
The SDK must contain `mpi.h` and the x64 `msmpi64.lib`; SDK files are not committed.

## Partitioners

Besides the built-in `simple`, `hierarchical`, `manual` and `random` methods, the
packages include the graph partitioners:

| Method | Library | Use |
|---|---|---|
| `scotch`, `metis` | Scotch 7.0.12, METIS 5.2.1 with GKlib | `decomposePar`, serial or parallel |
| `ptscotch`, `zoltan` | PT-Scotch 7.0.12, Zoltan 3.90 | Parallel redistribution and load balancing (MS-MPI) |

`scripts/test-windows-partitioners.ps1 -RuntimeRoot <package> -OutputDirectory <new-folder> -Processes 4`
checks all four. To build them, cross-build the third-party sources with
`scripts/build-thirdparty-partitioners.sh` (Scotch and Zoltan from OpenFOAM's
ThirdParty-14 repository, METIS and GKlib from KarypisLab), then run
`scripts/build-partitioners.sh` with the paths it prints. Their license texts are
packaged under `runtime-licenses`.

## StokesMesh (cfMesh)

The packages include cfMesh's meshers (`cartesianMesh`, `tetMesh`, `pMesh`,
`cartesian2DMesh`, `generateBoundaryLayers`, `improveMeshQuality` and the surface
utilities), built from [StokesMesh](https://github.com/dhanninacs/StokesMesh), our
fork of cfMesh for OpenFOAM 14. It goes on from Mitchell Stolk's
[cfMesh-OpenFOAM13](https://github.com/Ultravis66/cfMesh-OpenFOAM13), which was
shipped before; programs and dictionaries keep their names.

`stokesmesh` comes with them: structured blocks and swept bodies, bodies that share
their faces, repairs to a finished mesh or an STL surface, exports, and
[a surface mesh first, then the volume filled from it](https://github.com/dhanninacs/StokesMesh/blob/main/docs/FILLING.md)
with tetrahedra, polyhedra, or cubes with either (`stokesmesh fill`, with the included Gmsh).
A dirty STL is looked at with `stokesmesh surface-details` and cleaned with
`surface-clean`; `stokesmesh advise` says what is wrong with a mesh, where, and what to try.
`stokesmesh --help` lists it all, and StokesMesh's
[settings](https://github.com/dhanninacs/StokesMesh/blob/main/docs/SETTINGS.md)
what is new in `meshDict`.

**`checkMesh` is the fast one.** Typed in the FoamWin shell without options, or with
`-case` only, it runs `stokesmesh check`: the same checks and the same report, on all
cores. A box of 23 million cells took 2.9 s (32 threads); OpenFOAM's own had not
finished after an hour. For OpenFOAM's program type `checkMesh.exe`, or give any other
option (`-allGeometry`, `-latestTime`). It also runs by itself for a mesh that
`stokesmesh` cannot read, such as a decomposed one. Scripts that call `checkMesh.exe`
are not affected. The fast check writes no sets of bad cells.

After `checkMesh`'s own lines it goes on with what a flow solver looks at when it reads a
mesh: volumes and face handedness from the solver's centres, faces that wind up and down,
faces that are there twice, wall distance, orthogonal quality, squish, aspect ratio and the
volume ratio of neighbours, each with the place of the worst. So a mesh that
`checkMesh.exe` passes can fail here. `stokesmesh check --checkmesh-only` leaves these out.

**For Fluent** `stokesmesh export . --fluent mesh.msh` writes one mesh for all bodies: each
body is a cell zone with its name, a wall that two bodies share becomes a coupled wall, and
inlets, outlets, symmetry and walls keep their names.

Run `./of14-cfmesh-test.ps1` to mesh the included cube with boundary layers and
check it. To build them, run `scripts/build-stokesmesh.sh` with `STOKESMESH_SOURCE`
set to a clone; its first lines say what the Rust tool needs. STL patches without a type are read as `empty`; set their type
with a `renameBoundary` entry in `meshDict`, as the example does.

## coupledSimpleFoam

The packages include `coupledSimpleFoam`, a steady incompressible solver that solves
velocity and pressure as one coupled system, built from
[coupledSimpleFoam](https://github.com/dhanninacs/coupledSimpleFoam) at commit
`a598abc`, in two builds:

- `bin/coupledSimpleFoam.exe`: the serial Eigen backend (`COUPLED_NO_PETSC=1`), which
  needs no MPI. Its `heatedDuct` tutorial gives the same result as the Linux build to
  every printed digit (11 iterations, Nusselt number 7.5416 against the exact 7.5407).
- `bin/msmpi/coupledSimpleFoam.exe`: the PETSc backend over Microsoft MPI, with PETSc,
  hypre and a C BLAS/LAPACK linked in statically. It imports `msmpi.dll`, so
  `of14-shell.ps1` puts `bin/msmpi` ahead of `bin` only when Microsoft MPI is
  installed, as it does for `lib/msmpi`; it also runs on one core.

Run in parallel natively, the PETSc build matches the Linux one: a 1M-cell laminar
square duct (Re 100, 6 MS-MPI ranks, Schur field split with hypre BoomerAMG)
converged in 16 outer iterations and 77 s, against 70 s on WSL with the same
settings, with the same friction factor to every printed digit (fRe 14.1396 against
Shah & London's 14.227).

To build them, first run `scripts/build-petsc.sh` with the Microsoft MPI SDK
installer (`msmpisdk.msi`), PETSc, hypre and f2cblaslapack source tarballs and
`PETSC_BUILD_ROOT` set to a new directory (it needs `msiextract`, Ubuntu
`msitools`, and downloads nothing; tested with PETSc 3.22.2, hypre 2.32.0,
f2cblaslapack 3.8.0.q2 and MS-MPI SDK 10.1.1). Then run `scripts/build-coupled.sh`
with `COUPLED_SOURCE` set to a clone of the repository, `EIGEN_INCLUDE` set to the
Eigen 3 headers (Ubuntu: `/usr/include/eigen3`), and the `PETSC_DIR`, `PETSC_ARCH`
and `MSMPI_ROOT` that `build-petsc.sh` prints. Without `PETSC_DIR` only the serial
build is made.

### On an NVIDIA GPU

`bin/amgx/coupledSimpleFoam.exe` is coupledSimpleFoam's GPU build, from its
`feat/amgx-backend` branch at commit `173f8bc`. It solves the coupled
pressure-velocity system as one 4×4 block matrix with NVIDIA
[AmgX](https://github.com/NVIDIA/AMGX) 2.5.0 (BSD-3-Clause), and the temperature and
other scalar equations with AmgX too. Its conjugate mode solves the temperature of the
fluid and of every solid as one system. Start it from the FoamWin shell as
`coupledSimpleFoamAmgX`, which adds the CUDA libraries to its PATH:

```powershell
coupledSimpleFoamAmgX                 # a case with COUPLED { linearSolver AmgX; ... }
coupledSimpleFoamAmgX -region fluid   # conjugate: COUPLED { solidRegions (solid); rhoCp ...; }
```

It needs an NVIDIA GPU of compute capability 7.5, 8.x, 8.9 or 12.0 (Turing,
Ampere, Ada and Blackwell workstation cards), a current NVIDIA driver, and the
[CUDA Toolkit 12](https://developer.nvidia.com/cuda-downloads), whose cuBLAS,
cuSPARSE and cuSOLVER it loads. Those are not shipped: the shell finds them through
`CUDA_PATH`, or from the folders in `FOAMWIN_CUDA_BIN` (`;`-separated): without administrator
rights, install the runtime as pip wheels (`python -m pip install --no-deps --target D:\cuda12
nvidia-cublas-cu12 nvidia-cusparse-cu12 nvidia-cusolver-cu12 nvidia-nvjitlink-cu12
nvidia-cuda-runtime-cu12`, about 1.7 GB) and list their `nvidia\<name>\bin` folders there. One
process drives one GPU. `amgxSmoother GS|DILU` and `amgxConfig` tune the AmgX solver. The case settings are in coupledSimpleFoam's
`doc/GPU-AMGX.md`.

Measured on an RTX 4000 Ada (20 GB) and an i9-13900, natively on Windows, public
cases at 2.1M cells; the coupled CPU solver ran on 10 MS-MPI ranks:

| Case | GPU | Coupled, CPU | × | OpenFOAM's solver, CPU | × |
|---|---:|---:|---:|---:|---:|
| Square duct, isothermal | 45.8 s | 166.9 s | 3.6 | 904.3 s (`foamRun incompressibleFluid`) | 19.7 |
| Square duct, heated | 73.3 s | 245.8 s | 3.4 | 1710.9 s (`foamRun fluid`) | 23.3 |
| Conjugate duct (0.88M fluid, 1.1M solid cells) | 33.7 s | – | – | 474.8 s (`foamMultiRun`) | 14.1 |

The answers agree: the heated wall flux is 76.70728 on every coupled path, and the
conjugate interface temperature is within 7e-5 K of `foamMultiRun`'s.

To build it, run `scripts\build-amgx.ps1` on Windows (Visual Studio 2022 Build Tools,
CMake and the CUDA Toolkit 12; `-Source` is the unpacked AmgX v2.5.0 source). Then run
`scripts/build-coupled.sh` with `AMGX_WINDOWS_BUILD` set to that build's `Release`
folder, `AMGX_INCLUDE` to the AmgX source's `include` folder, and `MSVC_RUNTIME_DIR`
to Visual Studio's `Microsoft.VC143.CRT` redistributable folder, whose C++ runtime is
shipped beside `amgxsh.dll`. `make-installer.sh` then needs `AMGX_WINDOWS_BUILD` too,
for AmgX's license texts.

### gpuSimpleFoam: segregated SIMPLE on an NVIDIA GPU

`bin/amgx/gpuSimpleFoam.exe` (with `gpuSimple.dll`) is
[gpuSimpleFoam](https://github.com/dhanninacs/gpuSimpleFoam) at `e50451f`.
It is `foamRun -solver incompressibleFluid` for steady cases with the whole outer iteration on one GPU:
- momentum;
- the pressure equation (gpuAMG, or AmgX with `gpuAMG no;`);
- the flux and velocity corrections;
- `kEpsilon` with wall functions;
- the residuals.

It follows OpenFOAM's discretisation term by term, so it gives `foamRun`'s answer, and it
stops by name on any scheme, boundary condition or model it does not implement. Run it
from the shell in a `foamRun` case:

```powershell
gpuSimpleFoam
```

Scope:
- laminar or RAS `kEpsilon` (`kqRWallFunction`, `epsilonWallFunction`, `nutkWallFunction`);
- `fixedValue`, `zeroGradient`, `inletOutlet`, `symmetry`, `totalPressure`, `pressureInletOutletVelocity`;
- `Gauss linear` or `cellLimited` gradients;
- `bounded Gauss upwind/linear/linearUpwind` for U and `limitedLinear` for k and epsilon;
- one `porosityForce` (`DarcyForchheimer`).

It has the same GPU and CUDA 12 requirements as the coupled GPU build.

Measured on OpenFOAM's `windAroundBuildings` with a porous vegetation zone (185k cells,
`kEpsilon`; #6), on an RTX 4000 Ada:

| Solver | s per iteration | To `foamRun`'s residual plateau | 3000 iterations |
|---|---:|---:|---:|
| `gpuSimpleFoam`, natively on Windows | 0.017 | ~6 s | 51 s |
| `foamRun`, 10 MPI ranks | 0.082 | ~11 s | 247 s |
| `foamRun`, serial | 0.32 | ~81 s | – |
| `coupledSimpleFoamAmgX`, `pseudoCo 5` | 0.51 | ~51 s | – |

The pressure equation is solved with gpuAMG, FoamWin's own solver, which is 1.5–4× faster than AmgX
on this card. Up to win.21 AmgX was the default; `gpuAMG no;` in the `p` solver dictionary selects it
(the table above was measured with it). The same solver is available to any
OpenFOAM solver through `bin/amgx/libgpuAMGSolvers.dll`, for symmetric equations (p, pcorr,
p_rgh), serial or under `-parallel`:

```c++
libs ("libgpuAMGSolvers.so");                         // system/controlDict
p      { solver gpuAMG; tolerance 1e-6; relTol 0.01; }  // system/fvSolution
pFinal { $p; relTol 0; }
```

See gpuSimpleFoam's README for its options (`gpuAMGKeepWarm`, `gpuAMGTiming`) and measurements.

A case with a `COUPLED` dictionary in `fvSolution` (a coupledSimpleFoam case) runs coupledSimpleFoam's
coupled p-U method with the whole outer iteration on the GPU, including energy, conjugate heat
transfer and `foamMultiRun` cases with several fluid regions. Run `gpuSimpleFoam` in the case as above.

To build it, run `scripts\build-gpusimple.ps1` on Windows for `gpuSimple.dll`
(nvcc and MSVC, against the AmgX build above). Then run `scripts/build-gpusimple.sh`
with `GPUSIMPLE_SOURCE`, `GPUSIMPLE_BUILD_ROOT` and `GPUSIMPLE_WINDOWS_BUILD`, after
`build-coupled.sh`'s AmgX build.

### Deferring diagnostics in steady GPU runs

gpuSimpleFoam copies fields back to the host on the iterations where a function object
reads them. `residuals` and the `stopAt...` objects read none, and common monitors such as
`volFieldValue`, `probes` and `forceCoeffs` are copied for only when they write, so a longer
`writeInterval` makes them cheaper. Any other type still costs a copy every iteration
([the full list](https://github.com/dhanninacs/gpuSimpleFoam/blob/e50451f/README.md)).
Up to win.19, any function object did.

If the only function object computes the maximum speed and you only need the
final value, run these commands from the case directory in the FoamWin shell:

```powershell
gpuSimpleFoam -noFunctionObjects
foamPostProcess -latestTime -fields '(U p)'
```

This skips **all** function objects during the solve. Keep them enabled if
they affect the solution, control stopping, or record a time history you need.
Postprocessing can only recover diagnostics from saved fields.

To measure the overhead on your machine, run the following from the repository
root with an installed runtime and a new output directory:

```powershell
.\scripts\bench-gpu-monitor.ps1 -RuntimeRoot C:\foamWin -OutputDirectory C:\runs\monitor-test -Size 80 -Steps 100
```

The script runs the same gpuAMG cavity with and without a per-step maximum-speed
monitor. It checks the sample counts and compares the final maximum speeds.
Wall time includes solver startup. Loop time comes from the solver log.
Both exclude meshing and the separate postprocessing command.

## Agent skills

[`skills/`](../skills/) holds Agent Skills (`SKILL.md`) that teach an AI coding agent such as
Claude Code to run FoamWin: the CPU solvers (`foamwin-cpu-solvers`), coupledSimpleFoam
(`foamwin-coupled-solver`) and its GPU build (`foamwin-gpu-solver`). Copy the folders into
`%USERPROFILE%\.claude\skills` to install them.

## Attaching a CFD application

The native engine includes surfaceFeatures, foamPostProcess and foamToVTK,
plus the existing meshing, solver and parallel tools. `of14-env.ps1` returns a
JSON environment and tool inventory for a Windows host adapter; no Bash is needed.
Run `./of14-runtime-test.ps1` to validate feature extraction, modern solving,
velocity post-processing and VTK export. See the source repository's
[attachment guide](https://github.com/dhanninacs/foamWin/blob/main/docs/NATIVE-ENGINE.md)
for the interface and Windows runner requirements. The GUI application and CAD/VTK
Python dependencies are separate from this engine.
