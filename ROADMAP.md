# Roadmap

Where FoamWin and its GPU solvers are going, and in what order. Each item that is being
worked on has an issue; the rest is direction, not a promise. Suggestions and pull requests
are welcome on any of it.

## Where the effort goes

FoamWin's own ground:

- **Windows-native** OpenFOAM, with no WSL, Docker or MSYS2 at run time.
- **OpenFOAM Foundation v14.**
- **Heat transfer.** The coupled p-U solver and conjugate heat transfer, on the CPU and on the GPU.
- **CPU clusters as well as GPUs.** The coupled solver should be the fast choice on a workstation or
  an HPC cluster without a GPU too, for plain, CHT and multi-region cases.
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
step than `solver AmgX;` at 1-1.7M cells. Parallel runs now assemble the matrix on the GPU too
([gpuSimpleFoam#19](https://github.com/dhanninacs/gpuSimpleFoam/pull/19)): a 1M-cell pressure solve on 4 ranks
went from 52 to 39 ms. Next: gpuAMG for coupledSimpleFoam's pressure block.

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

**Status (2026-12-11):** the planned pieces are done and merged; none is in a FoamWin release yet.

- gpuSimpleFoam runs a coupledSimpleFoam case on the GPU when `fvSolution` has a `COUPLED`
  dictionary ([gpuSimpleFoam#10](https://github.com/dhanninacs/gpuSimpleFoam/pull/10)). The
  block system is assembled and solved there, matching coupledSimpleFoam to round-off.
- Its own block AMG, gpuAMG ([#11](https://github.com/dhanninacs/gpuSimpleFoam/pull/11)), made
  the linear solves 5-10x faster than block AmgX. Reusing its hierarchy for 30 solves
  ([#12](https://github.com/dhanninacs/gpuSimpleFoam/pull/12)) took another 20-25% off.
- `porosityForce` and `limitMag` ([#13](https://github.com/dhanninacs/gpuSimpleFoam/pull/13))
  work as in coupledSimpleFoam.
- Energy and conjugate heat transfer
  ([#14](https://github.com/dhanninacs/gpuSimpleFoam/pull/14)) assemble the fluid and solid
  temperatures as one system on the GPU. They match coupledSimpleFoam to 1e-10, and a
  553k-cell conjugate case ran in 32 s against 1020 s.
- The temperature solve now keeps its AmgX solver, and `conjugateRelTol` (as in coupledSimpleFoam)
  halved a 553k-cell conjugate run (64 s to 33 s, the same answer to 5e-10). The coupled mode runs
  seven of coupledSimpleFoam's nine tutorials, 2-D ones included, and matches them.
- Cyclic patches ([#17](https://github.com/dhanninacs/gpuSimpleFoam/pull/17)) and kOmegaSST
  ([#18](https://github.com/dhanninacs/gpuSimpleFoam/pull/18)), in both modes. stripChannelRAS
  matches `foamRun` to 5e-12 when both are converged, and all nine coupledSimpleFoam tutorials
  pass their own checks on the GPU.

## Phase 4: the coupled solver on CPU clusters

Many users have no GPU but do have a workstation or a cluster. coupledSimpleFoam's
outer-iteration count barely grows with the mesh (21 to 29 from 269k to 2.15M cells, against
SIMPLE's 221 to 555). So the CPU solver should win wherever the meshes are large, provided each
iteration is cheap and the work spreads over nodes. Today it does neither well enough:

- **Small cases lose.** Below about 300k cells, segregated SIMPLE is still faster, because a
  coupled iteration costs far more than a SIMPLE one.
- **It scales only to about six cores.** On the 2.15M-cell duct the tuned configuration takes
  213 s on 6 ranks and 216 s on 20. The cause is memory bandwidth, not the algorithm, and that
  is exactly what more nodes add, provided the solver communicates little.
- **The fast setup has to be tuned by hand.** The 2.3x win at 2.15M cells needs a
  hand-written PETSc options string (`doc/BENCHMARKS.md` 9.2), and it costs time on small meshes.
- **Conjugate heat transfer is serial.** Under `-parallel` the energy solve stops at start-up
  ("the conjugate energy solve is serial"), so a CHT case can't use a cluster at all.
- **Multi-region means conjugate solids only.** There are no multiple fluid regions, and no
  case with several fluids and several solids.

Goal: coupledSimpleFoam faster than `foamRun` / `foamMultiRun` on the same cores for plain,
CHT and multi-region cases from about 100k cells up, with no hand tuning, scaling across nodes.

| Step | What | Measured by |
| --- | --- | --- |
| 4.1 Measure | Extend the Phase 1 harness to MPI on Linux and Windows (MS-MPI). Strong scaling 1 to 4 nodes, weak scaling at 0.5M cells per node, time per section (`timing yes` already splits it). Public cases only: cavity, ductKE, heatedDuct, the conjugate slab, and a multi-region one. | A baseline table. Every later step must beat it. |
| 4.2 Cheaper iterations | Assemble straight into a fixed CSR pattern with precomputed slots, as the GPU mode does, instead of triplets every outer iteration. Thread the face loops with OpenMP inside each MPI rank (hybrid). Remove the temporary fields in the Rhie-Chow and flux steps. | Assembly + flux time per iteration, at 1 and 24 cores. |
| 4.3 Our block AMG on the CPU | Port gpuAMG's block solver: pairwise aggregation on the pressure couplings, Galerkin 4x4 blocks, block-Jacobi smoothing, K-cycle, the cycle in FP32 inside an FP64 Krylov loop, hierarchy reuse. FP32 halves the memory traffic, the CPU's limit. Distributed: aggregate within each rank and gather the coarse levels onto fewer ranks. PETSc's Schur-hypre stays as the fallback. | Linear-solve time against the tuned PETSc configuration on the 2.15M-cell duct, and scaling past 6 cores. |
| 4.4 Defaults that need no tuning | Pick the solver, tolerances (adaptive Eisenstat-Walker), and reuse interval from the mesh size and the rank count. The tuned large-case recipe becomes automatic, and a small case gets a cheap one. | The harness at the old default against the new one, on every case. |
| 4.5 Parallel conjugate heat transfer | Decompose fluid and solid regions together (`decomposePar -allRegions`). Each rank assembles its fluid and solid rows into one distributed temperature system, with interface faces that may cross ranks (the mapped patches' own parallel mapping). Solve it with 4.3's scalar AMG. Remove the serial-only refusal. | The conjugate slab and heatedDuct-CHT agree with the serial run to 1e-10 on 1 to 16 ranks. Wall time against `foamMultiRun` on the same cores. |
| 4.6 Multi-region | Several fluid regions, each with its own p-U block system, solved in one call (block-diagonal across regions, so ranks stay balanced), plus several solids in one energy system. Make it read `foamMultiRun`'s case layout (`regionSolvers`), so an existing CHT case runs unchanged. | A public multi-region case (two fluids, one solid) against `foamMultiRun`. |
| 4.7 Small cases | Below the crossover: reuse the direct solver's symbolic factorisation, skip the Schur split when a single-level solve is enough, and lower the per-iteration fixed cost. | The crossover with SIMPLE moves from about 300k cells down toward 100k. |
| 4.8 Clusters in practice | Build recipes for PETSc and hypre (Spack on Linux, the FoamWin ZIP on Windows), SLURM and MS-MPI examples, process pinning and hybrid MPI x OpenMP guidance, and a `coupledSimpleFoam -parallel` check in CI. | A documented run of the 2.15M-cell duct on 4 nodes. |

Order, revised after the baseline ([coupledSimpleFoam doc/CPU-HPC.md](https://github.com/dhanninacs/coupledSimpleFoam/blob/main/doc/CPU-HPC.md)
has the research, the numbers and the reasons): 4.1, 4.5, 4.4, 4.3, 4.6, 4.2, then 4.7 and 4.8.
Assembly is only 5-8% of an iteration, so 4.2 moved down; the linear solves are the rest.

**Status (2026-12-12):**

- **4.1 done** ([coupledSimpleFoam#15](https://github.com/dhanninacs/coupledSimpleFoam/pull/15)): `tools/cpu-bench`,
  and a baseline on an i9-13900. The coupled method was 5-7x faster than `foamRun` on a
  heated duct, 1.1-1.2x slower on a closed cavity, and 2.5x slower than `foamMultiRun` on one
  core for CHT, where it could not run in parallel at all.
- **4.5 done** ([#16](https://github.com/dhanninacs/coupledSimpleFoam/pull/16),
  [#17](https://github.com/dhanninacs/coupledSimpleFoam/pull/17)): the conjugate temperature goes through
  PETSc BiCGStab + BoomerAMG and runs under `-parallel`, with interface pairs matched across ranks.
  On a 590k-cell fluid-solid case: 27.6 s on 1 rank, 12.4 s on 4 and 11.8 s on 8, against
  `foamMultiRun`'s 195.8 s on 1 (4-7x faster at every rank count measured).
- **4.4 done** ([#18](https://github.com/dhanninacs/coupledSimpleFoam/pull/18)): entries a case leaves
  out of `COUPLED` are chosen from the case (PETSc above 20,000 cells or in parallel, pseudo-time
  damping at `pseudoCo 10`, adaptive tolerance, preconditioner reuse), and the tuned PETSc string
  is the default. Pseudo-time damping no longer changes the converged answer. With a bare
  dictionary on 8 ranks the 512k cavity takes 62.3 s against `foamRun`'s 219.3 s (it was slower
  before) and the 512k duct 32.5 s against 113.1 s. The cavity still needs 67 outer iterations.
- **4.3 done** ([#19](https://github.com/dhanninacs/coupledSimpleFoam/pull/19)): `preconditioner blockAMG`,
  a CPU port of gpuAMG's block solver (pairwise aggregation, K-cycle, single-precision block-Jacobi,
  10-float blocks, a global coarse correction across ranks), is the PETSc default. On the 512k cavity
  the p-U solve is 1.83x faster than fieldsplit-Schur on 1 rank and 1.71x on 8, and a bare dictionary
  on 8 ranks takes 42.7 s (`foamRun` 219.3 s); on the 512k duct 1.33-1.38x. The 2x target is not
  fully met: a third of the solve is PETSc's own `MatMult` and orthogonalisation, and on the duct the
  temperature solve is now half the run.
- **4.6 one-fluid part done** ([#20](https://github.com/dhanninacs/coupledSimpleFoam/pull/20)): a
  `foamMultiRun` case with one fluid region and any number of solids runs unchanged. That covers
  `regionSolvers`, the fluid's `thermoType`, `p_rgh`, `coupledTemperature` interfaces between any two
  regions (solid-solid included), and `heatSource` fvModels in solids. On OpenFOAM's 3-region
  `multiRegion/CHT/heatedDuct` it takes 6.4 s on 1 rank and 2.6 s on 8, against steady
  `foamMultiRun`'s 100.1 s and 25.9 s. Temperatures agree to 0.05 K in the solids and 0.3 K in the fluid.
- **4.6 done:** several fluid regions. Each fluid's flow is solved in turn, then the temperature of
  every region as one system. On OpenFOAM's `shellAndTubeHeatExchanger` (two fluids, one solid,
  1.13M cells) coupledSimpleFoam converges in 1110 s on 8 ranks; `foamMultiRun` had not settled
  after 2464 s. The heat exchanged agrees with `foamMultiRun` to 0.12%. gpuSimpleFoam runs the
  same `foamMultiRun` cases unchanged on the GPU (713 s on one GPU, temperatures within 0.17 K),
  with coupledSimpleFoam's pseudo-time damping now in its coupled mode, on by default.
- **4.2 done, short of its target:** outer iterations 6-8% faster on the 512k-cell cavity (1 and
  8 ranks). Each cell's own block of the p-U system is now written once instead of once per face
  (51M entries down to 35M), and the parallel residual takes a single pass. Assembly is still 5%
  of an iteration at one rank against the 3% target; the p-U solve is 72%.
- **4.7 done, past its target:** the serial default used the direct solver up to 20,000 cells,
  far too slow in 3-D (a 14k-cell cavity: 254 s for 3 iterations against 5.5 s to convergence).
  It now stops at 1,000 cells in 2-D and 500 in 3-D; the tutorials run 3-100x faster, and on one
  core coupledSimpleFoam beats `foamRun` from about 14k cells (5.7x on a 262k-cell cavity),
  against the 100k target. gpuSimpleFoam's coupled mode is faster than its SIMPLE from 32k cells.
- **4.8 done, except the multi-node run:** coupledSimpleFoam's `doc/CLUSTER.md` has the PETSc and
  hypre builds (Ubuntu, Spack), MPI matching, a SLURM job script, rank and thread placement and
  FoamWin's MS-MPI build, and a CI workflow runs a 4-rank `-parallel` tutorial on every pull
  request. An unset `OMP_NUM_THREADS` no longer starts a thread per hardware thread in every
  rank: 4 ranks of stripChannel took 414 s instead of 3 s with another job on the machine, and
  now take 2.7 s. The 4-node run of the 2.15M-cell duct needs a cluster and is not done; the
  commands are in CLUSTER.md.

## Phase 5: transient

- Turbulence and energy in coupledSimpleFoam's transient mode, and second-order time
  ([foamWin#3](https://github.com/dhanninacs/foamWin/issues/3)).
- A GPU-resident PIMPLE solver for incompressible flow.
- Transient runs solve the pressure equation many times per step, so they depend on Phase 2.

Status:

- **5.1 done** ([coupledSimpleFoam#25](https://github.com/dhanninacs/coupledSimpleFoam/pull/25)): the
  transient mode takes `backward` as well as Euler, several outer correctors per step, RAS turbulence,
  the energy equation and OpenFOAM's `ddtCorr`. The new `cylinderTurek` tutorial (Schäfer–Turek 2D-2,
  Re 100) gives St 0.2977 and Cd max 3.211 at Δt 0.005 s, against the benchmark's 0.295–0.305 and
  3.22–3.24.
- **Transient conjugate heat transfer done** ([coupledSimpleFoam#26](https://github.com/dhanninacs/coupledSimpleFoam/pull/26)):
  on OpenFOAM's 3-region CHT heatedDuct the temperatures agree with `foamMultiRun` to 0.017 K at Δt 0.05 s.
- **Transient runs with several fluid regions done** ([coupledSimpleFoam#29](https://github.com/dhanninacs/coupledSimpleFoam/pull/29)):
  on the `transientTwoFluids` tutorial every region's mean temperature is within 0.02 K of `foamMultiRun`.
  It is still slower than `foamMultiRun` on a 124k-cell shell-and-tube case.
- **GPU-resident PIMPLE done** ([gpuSimpleFoam#22](https://github.com/dhanninacs/gpuSimpleFoam/pull/22) to
  [#25](https://github.com/dhanninacs/gpuSimpleFoam/pull/25)): gpuPimpleFoam runs `incompressibleFluid`'s transient
  cases with one outer corrector on the GPU, within 1e-10 of `foamRun` on OpenFOAM's tutorials.
- **Next:** buoyant flow with heat transfer (OpenFOAM's `fluid`) on the GPU.

## FoamWin itself

Along the way, as time allows:

- `foamwin run`: read `application` from `controlDict` and run it, choosing CPU or GPU and the number of
  ranks.
- `foamwin doctor`: check the GPU, driver, CUDA libraries and MS-MPI, and say what is missing.
- A winget package.

## Not planned

- Further tuning of the AmgX offload path, and AmgX's mixed precision.
- Porting solvers one by one to match other GPU projects' breadth. New GPU solvers follow the needs above.
