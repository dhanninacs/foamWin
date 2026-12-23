---
name: foamwin-gpu-solver
description: Run OpenFOAM cases on an NVIDIA GPU natively on Windows with FoamWin's coupledSimpleFoamAmgX (coupledSimpleFoam with NVIDIA AmgX) - steady incompressible flow, passive heat transfer, and conjugate heat transfer (fluid + solids in one temperature system) - including the CUDA requirements, the COUPLED dictionary for AmgX, the multi-region layout for CHT, expected speed-ups and troubleshooting. Use whenever a task mentions GPU CFD on Windows, AmgX, CUDA with OpenFOAM, coupledSimpleFoamAmgX, gpuSimpleFoam, bin/amgx, solidRegions, a GPU conjugate heat transfer run, or wants a faster steady solve on a workstation with an NVIDIA card.
---

# GPU solving with FoamWin (coupledSimpleFoamAmgX)

FoamWin (v14.0.0-win.7+) ships `bin/amgx/coupledSimpleFoam.exe`: coupledSimpleFoam whose linear
algebra runs on one NVIDIA GPU through AmgX. It is the `foamwin-coupled-solver` skill's solver
with `linearSolver AmgX`, so case setup is the same; this skill covers what differs.

| What | Setting | On the GPU |
| --- | --- | --- |
| Coupled p-U system | `COUPLED { linearSolver AmgX; }` | one 4x4 block matrix, BiCGStab + aggregation block AMG |
| Any scalar equation (T, k, omega) | `solvers { T { solver AmgX; ... } }` | AmgX AMG |
| Conjugate heat transfer | `COUPLED { solidRegions (...); rhoCp ...; }`, run with `-region <fluid>` | fluid and all solid temperatures as one system |

Measured on an RTX 4000 Ada vs an i9-13900 (public 2.1M-cell ducts): 3.4-3.7x the coupled CPU
solver on 10 MPI ranks, 20-25x `foamRun`, 14-15x `foamMultiRun` for CHT, with the same answers.

## gpuSimpleFoam: plain foamRun cases on the GPU (win.13+)

For a steady `foamRun -solver incompressibleFluid` case, laminar or `kEpsilon`, prefer
`gpuSimpleFoam`. It is the segregated SIMPLE loop itself on the GPU, so the case runs unchanged:
no `COUPLED` dictionary and no `pseudoCo` tuning.

```powershell
gpuSimpleFoam *> log.gpu        # in the foamRun case directory
```

- **Scope** (`realizableKE`, the ABL and Spalding conditions, `slip`, limited Laplacians and `limitMag` need win.14):
  - laminar or RAS `kEpsilon` / `realizableKE` with `kqRWallFunction`,
    `epsilonWallFunction` and `nutkWallFunction` (or `nutUSpaldingWallFunction`,
    or the atmospheric-boundary-layer `nutAtmosphericBoundaryLayerWallFunction`);
  - `fixedValue`, `noSlip`, `zeroGradient`, `slip`, `inletOutlet`,
    `atmosphericBoundaryLayerVelocity` / `...TurbulentKineticEnergy` /
    `...TurbulentEpsilon`, `symmetry`;
  - `Gauss linear` or `cellLimited Gauss linear k` gradients;
  - `bounded Gauss upwind|linear|linearUpwind` for U and `bounded Gauss upwind`
    or `bounded Gauss limitedLinear k` for k and epsilon;
  - `Gauss linear corrected|uncorrected|limited <coefficient>` Laplacians;
  - several `porosityForce` (`DarcyForchheimer`) models, coefficients in
    `porosityForce` or `porosityForceCoeffs`;
  - one `limitMag` `fvConstraint` on U.
  - `SIMPLE::nCorrectors` is ignored (one corrector always) and reported.
  - No other `fvConstraints`, no other turbulence model, no transient runs.
- **Unsupported entries:** anything else stops the run at start-up, naming the entry. Fall back to `foamRun` or `coupledSimpleFoamAmgX` then.
- **Answer:** the same as `foamRun`, to about 1e-10 when both solve tightly. The log has `foamRun`'s residual lines.
- **Speed:** 0.017 s per iteration on a 185k-cell outdoor wind case (`windAroundBuildings` with a porous zone). That is 5x `foamRun` on 10 MPI ranks, about 19x serial `foamRun`, and about 8x the coupled GPU build to the same residual plateau.
- **Unsteady wakes:** wind cases level off at a residual plateau rather than reaching `residualControl`. Judge them by that plateau and the fields.

## Requirements (check first)

- NVIDIA GPU, compute capability 7.5, 8.x, 8.9 or 12.0 (Turing, Ampere, Ada, Blackwell
  workstation). `nvidia-smi` must work.
- **The CUDA 12 runtime** (cuBLAS, cuSPARSE, cuSOLVER, nvJitLink; not shipped): either the CUDA
  Toolkit 12 (`CUDA_PATH`), or, without administrator rights, the pip wheels
  `python -m pip install --no-deps --target D:\cuda12 nvidia-cublas-cu12 nvidia-cusparse-cu12
  nvidia-cusolver-cu12 nvidia-nvjitlink-cu12 nvidia-cuda-runtime-cu12` (about 1.7 GB) with
  `FOAMWIN_CUDA_BIN` set to their `nvidia\<name>\bin` folders, separated by `;` (win.10+).
  Check in the shell: `Get-FoamWinCudaBin` returns the folders, or nothing.
- One process, one GPU: no `-parallel`. The mesh must fit in GPU memory (2.1M cells used < 8 GB).
- Steady, incompressible, temperature passive (no buoyancy), as for the CPU coupled solver.

## Run

```powershell
. "<install>\of14-shell.ps1" -Quiet
Set-Location D:\cases\duct
coupledSimpleFoamAmgX *> log.gpu                    # single region
coupledSimpleFoamAmgX -region fluid *> log.gpu      # conjugate case
```

`coupledSimpleFoamAmgX` is a shell function: it runs `bin/amgx/coupledSimpleFoam.exe` with
`bin/amgx` and the CUDA `bin` on PATH. Plain `coupledSimpleFoam` stays the CPU build. A program
driving FoamWin directly must do the same (put both folders on the child's PATH).

## Single-region settings

```c++
solvers
{
    T { solver AmgX; tolerance 1e-10; relTol 0.01; }   // when solveEnergy is on
}
COUPLED
{
    nOuterIterations  100;
    linearSolver      AmgX;
    amgxReuse         resetup;   // default; "none" does NOT converge
    amgxSmoother      GS;        // default; DILU = the pre-win.10 smoother
    pseudoTransient   yes;   pseudoCo 50;
    adaptiveTolerance yes;   relTolMax 1e-2; relTolMin 1e-8;
    pcReuseInterval   8;         // rebuild the AMG hierarchy every 8 outer iterations
    maxLinearIter     500;
    solveEnergy       yes;   Pr 0.7;                    // optional
    timing            yes;   // per-section wall times
    residualControl { U 1e-4; p 1e-4; T 1e-4; }
}
```

The rest of the case is the coupled solver's: kinematic `p`, `viscosityModel constant; nu ...;`,
`simulationType laminar;` (or kEpsilon / kOmegaSST), steady schemes.

## Conjugate heat transfer (fluid + solids)

The case is the multi-region layout `splitMeshRegions` writes:

1. Mesh with cell zones (e.g. `fluid`, `solid`), then
   `splitMeshRegions -cellZones '(fluid solid)' -overwrite -noFields`. Interfaces must be conformal
   (`fluid_to_solid` / `solid_to_fluid`).
2. `0/fluid/{U,p,T}`, `constant/fluid/{physicalProperties,momentumTransport}`,
   `system/fluid/{fvSchemes,fvSolution}` — a coupledSimpleFoam case for the fluid region.
   Interface patch: `U` noSlip, `p` zeroGradient, `T` **fixedValue** (the solve overwrites it).
3. Each solid: `0/<solid>/T` (interface `fixedValue`, outer faces `zeroGradient` or `fixedValue`),
   `constant/<solid>/physicalProperties` with `mixture { transport { kappa 200; } }`,
   `system/<solid>/fvSchemes` with a `laplacianSchemes` entry.
4. In `system/fluid/fvSolution`:

```c++
COUPLED
{
    linearSolver       AmgX;
    solveEnergy        yes;
    Pr                 0.7;
    solidRegions       (solid);   // every solid region
    rhoCp              4.17e6;    // fluid rho*cp, J/m^3/K (scales the fluid equation to W/K)
    conjugateSolver    AmgX;      // or Eigen (CPU)
    conjugateTolerance 1e-9;
    conjugateMaxIter   2000;
}
```

5. One case-level `system/controlDict` (endTime = outer iterations, deltaT 1); run
   `coupledSimpleFoamAmgX -region fluid`. Function objects take `region=fluid`.

The log prints `Conjugate region solid: N cells, kappa = ...`, `Conjugate interface fluid <-> solid:
N matched faces` and an energy check each iteration. Limits: one fluid region; solid-solid contacts,
radiation, volumetric sources and temperature-dependent properties are not supported (use
`foamMultiRun` for those). A solid's outer faces can carry `fixedValue` temperatures.

## Transient runs and other solvers (win.9+)

`bin/amgx/libamgxSolvers.dll` makes `solver AmgX;` available to any solver, for example the
pressure of a transient `foamRun -solver incompressibleFluid` run:

```c++
libs ("libamgxSolvers.so");                         // system/controlDict
p      { solver AmgX; tolerance 1e-6; relTol 0.05; }    // system/fvSolution
pFinal { $p; relTol 0; }
pcorr  { solver AmgX; tolerance 1e-2; relTol 0; }      // needed with a refiner
```

Load the FoamWin shell with the CUDA Toolkit installed (it puts `bin/amgx` on PATH). It follows
the `refiner` (adaptive mesh refinement), and from win.16 runs under `-parallel` (the ranks gather
the matrix to one GPU) with processor and cyclic patches. **Only
for large meshes**: every GPU solve has a fixed latency, so on tens of thousands of cells PCG or
GAMG on the CPU is faster (a 5k-cell cylinder ran 9x slower on AmgX). A transient coupled
(PIMPLE) GPU solver does not exist yet.

### solver gpuAMG (win.17+)

`bin/amgx/libgpuAMGSolvers.dll` offers FoamWin's own GPU solver the same way, for symmetric
equations only (p, pcorr, p_rgh; an asymmetric one gets OpenFOAM's "Unknown asymmetric matrix
solver"). Prefer it over `solver AmgX;` for pressure: 7-34 % faster per step at 1-1.7M cells.

```c++
libs ("libgpuAMGSolvers.so");                         // system/controlDict
p      { solver gpuAMG; tolerance 1e-6; relTol 0.01; }  // system/fvSolution
```

Serial or `-parallel`. `gpuAMGKeepWarm <seconds>` (default 10, 0 = off) keeps the GPU at working
clocks between solves; `gpuAMGTiming yes` prints per-phase milliseconds. `gpuSimpleFoam`
and `gpuPimpleFoam` use it by default from win.22; `gpuAMG no;` in the `p` dictionary selects AmgX
(up to win.21, `gpuAMG yes;` was needed).

## Robustness and configuration (win.10+)

- `amgxSmoother GS` (default) or `DILU` picks the AMG smoother; GS is the robust one on stretched,
  high-aspect-ratio cells (FoamWin #4). `amgxConfig "..."` replaces the whole AmgX configuration.
- A diverged linear solve stops the run with a message naming `amgxSmoother GS` / `pseudoCo`.
- `amgxPrecision mixed` is refused (AmgX 2.5's mixed mode fails).
- A program driving FoamWin: `of14-env.ps1 -Gpu` returns the PATH with `bin/amgx` and the CUDA
  folders, and a `gpu` block (`available`, `executable`, `library`, `cudaBin`).

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `The GPU solver needs the NVIDIA CUDA Toolkit 12` | Install CUDA 12, reopen the shell; check `CUDA_PATH`. |
| Every coupled linear solve hits `maxLinearIter`, then NaN or `solver_resetup failed: Internal error` | Stretched cells with the DILU smoother: use `amgxSmoother GS` (the default from win.10), or a smaller `pseudoCo`. |
| `The GPU solver needs the CUDA 12 runtime` with the DLLs from pip | Set `FOAMWIN_CUDA_BIN` to every `nvidia\<name>\bin` folder, `;`-separated, and reopen the shell. |
| Exit `0xC0000135` | Started without the CUDA `bin` / `bin\amgx` on PATH: use `coupledSimpleFoamAmgX`. |
| Segfault in `nvcuda64.dll` / `nvdxgdmal64.dll` under `cuInit` at start-up, on Windows Server over Remote Desktop | The executable lacks the Terminal-Server-aware PE flag (win.7). Fixed in win.8: every FoamWin executable carries it. For an older build, `python scripts/set-tsaware.py <folder>` marks a copy (FoamWin #1). |
| `AMGX ERROR` about the device / no kernel image | GPU architecture not in 7.5/8.x/8.9/12.0, or driver too old. |
| Out of memory | Mesh too big for the card; use the CPU PETSc build in parallel. |
| Krylov stalls then floating-point exception | `amgxReuse none` set: use `resetup`. |
| Interface faces not matched (CHT) | Non-conformal interface; remesh with the zones in one mesh before splitting. |
| Slower than expected | Part of each iteration (operator and matrix assembly, the conjugate energy system) runs on the CPU; set `timing yes` to see where the time goes. On cards with slow FP64, `amgxSolver PCG; amgxSmoother JACOBI;` is the fastest pressure recipe measured (`amgxPrecision mixed` is refused). |
