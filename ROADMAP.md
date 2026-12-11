# Roadmap

Where FoamWin and its GPU solvers are going, and in what order. Each item that is being
worked on has an issue; the rest is direction, not a promise. Suggestions and pull requests
are welcome on any of it.

## Where the effort goes

FoamWin's own ground:

- **Windows-native** OpenFOAM, with no WSL, Docker or MSYS2 at run time.
- **OpenFOAM Foundation v14.**
- **Heat transfer.** The coupled p-U solver and conjugate heat transfer, on the CPU and on the GPU.
- **Workstation and consumer GPUs.** Most of them run FP64 at 1/32 to 1/64 of their FP32 rate, so a GPU
  solver that is fast only on data-centre cards misses most FoamWin users.

Two things the work so far has shown:

- **A GPU solver is fast when the whole iteration stays on the GPU.** Sending only the linear solve to the
  GPU (`solver AmgX;`) pays for copying and re-setting-up the matrix every iteration. Under `-parallel` it
  is correct to 1e-12 against GAMG, but on an FP64-weak card GAMG on 4 to 8 cores is still faster. It
  stays as a convenient way onto the GPU; it is not where the speed will come from.
- **The pressure solver decides the speed.** On FP64-weak cards that means a multigrid preconditioner run
  in FP32 inside an FP64 Krylov solve. AmgX 2.5's mixed mode fails, so that solver has to be our own.

## Phase 1: trust and tooling

Small items that make every later step checkable.

| Item | Issue |
| --- | --- |
| Cross-build FoamWin on every pull request; check the Terminal-Server flag and the file list | [foamWin#11](https://github.com/dhanninacs/foamWin/issues/11) |
| Regression checks against CPU OpenFOAM, cell by cell, each with a control that must fail | [foamWin#12](https://github.com/dhanninacs/foamWin/issues/12) |
| A benchmark harness: median time per step on public cases, small to large meshes, losses included | [foamWin#13](https://github.com/dhanninacs/foamWin/issues/13) |
| gpuSimpleFoam: a published support matrix, and a notice or refusal for anything outside it | [gpuSimpleFoam#5](https://github.com/dhanninacs/gpuSimpleFoam/issues/5) |
| `solver AmgX;`: default to PCG + JACOBI for symmetric matrices | [coupledSimpleFoam#11](https://github.com/dhanninacs/coupledSimpleFoam/issues/11) |

## Phase 2: our own GPU pressure solver

Status: started. gpuSimpleFoam has it as an opt-in, `gpuAMG yes;` in the `p` dictionary
([gpuSimpleFoam#7](https://github.com/dhanninacs/gpuSimpleFoam/pull/7),
[#8](https://github.com/dhanninacs/gpuSimpleFoam/pull/8)). On an RTX 4000 Ada its pressure solves
are 1.5-4x faster than AmgX's from 185k to 4.1M cells. It is also an `lduMatrix` solver,
`solver gpuAMG;`, for the symmetric equations of any OpenFOAM solver, serial or `-parallel`
([gpuSimpleFoam#9](https://github.com/dhanninacs/gpuSimpleFoam/pull/9)). In `foamRun` it is 10-25% faster per
step than `solver AmgX;` at 1-1.7M cells. Next: GPU-side assembly in parallel runs, and gpuAMG for
coupledSimpleFoam's pressure block.

- Aggregation AMG with the V-cycle in FP32, inside an FP64 conjugate-gradient solve.
- The Krylov loop stays on the GPU (CUDA graphs), and the hierarchy is reused across iterations while the
  mesh doesn't change.
- Used first by gpuSimpleFoam, then offered as an `lduMatrix` solver for any OpenFOAM solver, alongside
  `solver AmgX;`.
- Measured with the Phase 1 harness on an FP64-weak card, where AmgX is weakest.

## Phase 3: the coupled solver resident on the GPU

- Assemble coupledSimpleFoam's block system on the GPU instead of building it on the CPU and uploading it
  every iteration.
- Solve the conjugate energy system on the GPU.
- Keeps the coupled algorithm's lower iteration count and adds the resident-GPU gain on top.

**Status (2026-12-11):** started. gpuSimpleFoam runs a coupledSimpleFoam case on the GPU when
`fvSolution` has a `COUPLED` dictionary
([gpuSimpleFoam#10](https://github.com/dhanninacs/gpuSimpleFoam/pull/10)): the block system is
assembled on the GPU and solved there, matching coupledSimpleFoam to round-off. Its own block AMG
solver, gpuAMG ([gpuSimpleFoam#11](https://github.com/dhanninacs/gpuSimpleFoam/pull/11)), made the
linear solves 5-10x faster than block AmgX and whole runs 2-4x faster at 262k-1M cells. Next:
keeping the hierarchy between solves (its setup is now a large share at 1M cells), porosity and
`limitMag`, then the conjugate energy system. Not in a FoamWin release yet.

## Phase 4: transient

- Turbulence and energy in coupledSimpleFoam's transient mode, and second-order time
  ([foamWin#3](https://github.com/dhanninacs/foamWin/issues/3)).
- A GPU-resident PIMPLE solver for incompressible flow.
- Transient runs solve the pressure equation many times per step, so they depend on Phase 2.

## FoamWin itself

Along the way, as time allows:

- `foamwin run`: read `application` from `controlDict` and run it, choosing CPU or GPU and the number of
  ranks.
- `foamwin doctor`: check the GPU, driver, CUDA libraries and MS-MPI, and say what is missing.
- A winget package.

## Not planned

- Further tuning of the AmgX offload path, and AmgX's mixed precision.
- Porting solvers one by one to match other GPU projects' breadth. New GPU solvers follow the needs above.
