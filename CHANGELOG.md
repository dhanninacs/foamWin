# v14.0.0-win.30 — a better start for steady runs, and filling that does not depend on Gmsh

New in the FoamWin shell:

- **`startFields`** gives a steady case that starts at rest a better start: type it before `foamRun`. A flow with a given inlet gets the potential flow; laminar natural convection in a closed space gets 50 iterations of a thicker fluid first. Anything else is left alone, and it says why. A cylinder at Re 20 took 144 iterations instead of 190, the drag of a ball in a tunnel settled after 94 instead of 220, and a closed box at Ra 1e5 converged where it blew up before. [How](https://github.com/dhanninacs/foamWin/blob/main/docs/MANUAL.md#a-better-start-than-rest). ([#49](https://github.com/dhanninacs/foamWin/pull/49))

New in the meshers:

- **`fill` can make its tetrahedra itself.** Where Gmsh fails, StokesMesh's own way takes over and the log says so; `--filler own` or `--filler gmsh` chooses one. It uses all cores and gives the same mesh on any number of them. It makes more cells than Gmsh from the same surface. A box that cubes go up to (`--square`), with a body standing on it, still needs Gmsh. ([StokesMesh#86](https://github.com/dhanninacs/StokesMesh/pull/86))
- **`--walls-except inlet,outlet`** in place of `--walls`: every other solid is a wall with layers, so none is forgotten. The output says where the layers of a wall run out beside a solid that goes on just as flat; `--strict` stops there. ([#83](https://github.com/dhanninacs/StokesMesh/pull/83))
- **`--across 3`** for `surface-remesh` and `fill-bodies` puts at least so many triangles side by side across narrow flat faces, such as the edge of a thin part. ([#84](https://github.com/dhanninacs/StokesMesh/pull/84))
- **`stokesmesh export --cgns`** keeps every body by its name, and says which are solid. ([#90](https://github.com/dhanninacs/StokesMesh/pull/90))

Better:

- **Layers in a narrow slot get thinner together** instead of leaving single points of the wall bare. On the shape it was found on, 245 of 13,177 wall points had no layers and now none; the polyhedra have 644 faces over the limits instead of 2,352. It is still a hard shape. ([#88](https://github.com/dhanninacs/StokesMesh/pull/88))
- **`cartesianMesh`, `tetMesh` and `pMesh` give the same mesh every time**, also while the computer is busy. ([#89](https://github.com/dhanninacs/StokesMesh/pull/89))
- **`fill-bodies` turns triangles that face mixed ways round** by itself. Before, it stopped at "folded onto each other". ([#87](https://github.com/dhanninacs/StokesMesh/pull/87))

The meshers come from StokesMesh `c1e3232` (was `45d73c8`). The solvers are win.22's: gpuSimpleFoam `e50451f`, coupledSimpleFoam `44604f1`. `linearUpwindV` (gpuSimpleFoam#55) and the `realizableKE` fix (gpuSimpleFoam#56) are not in this release: they need a build on a computer with CUDA.

FoamWin:

- Checked natively from the ZIP: the smoke, runtime, parallel mesh (4 processes) and mesher tests; `startFields` before a steady flow over a step; `fill` with Gmsh, with our own way, and with Gmsh out of reach, each passed by `checkMesh.exe`; a CGNS export; 81 of StokesMesh's 82 feature tests (`ship_hull` needs a compiler on Linux); and meshing in parallel on 1 to 8 processes, with the same cells as win.29 on the gyroid.
- Only the meshers, their library and the shell script differ from win.29; every other file is the same to the byte.
- The installer was built from the same files but not run before the release.

# v14.0.0-win.29 — meshes rated as Fluent rates them, and fewer poor cells

New in the meshers:

- **The mesh check rates cells as Fluent does.** Where a face folds over itself, a flow solver counts that part against it, and the centres of the face and its cell lie elsewhere. win.28's `checkMesh` in the shell missed that and rated some cells too high: check meshes again that only just passed there. On two meshes of a made-up part the lowest orthogonal quality is now Fluent 2025 R2's to the six digits it prints. ([StokesMesh#82](https://github.com/dhanninacs/StokesMesh/pull/82))
- **Polyhedra have fewer poor cells.** The repairs go by the same centres, and the last cells are seen to one by one. Over StokesMesh's 20 benchmark shapes no polyhedral mesh has a cell under 0.1 orthogonal quality any more; before, 4 of 40 had.
- **Layers on rough parts pass the skewness check.** Where faces of the layers stay too skewed, `fill` starts again without layers at those points and keeps the better mesh. A motorbike with ten layers now passes `checkMesh` as polyhedra and as poly-hexcore. ([StokesMesh#80](https://github.com/dhanninacs/StokesMesh/pull/80), [#81](https://github.com/dhanninacs/StokesMesh/pull/81))
- **`fill-bodies` meshes its bodies side by side** on the same number of cores.
- **`layers-seen`** counts a layer whose upper face has other corners than the lower.

A made-up part (staggered fins between two plates, two bodies, 10 layers, 183,000 polyhedra, 4 cores), both by the new check:

| | win.28 | win.29 |
|---|---|---|
| Lowest orthogonal quality | 0.0987 | 0.1006 |
| Faces over 70° | 26 | 16 |
| Time to fill | 33 s | 50 s |

**Filling with polyhedra takes longer.** The 20 benchmark shapes:

| | win.28 | win.29 |
|---|---|---|
| Polyhedra, all | 109 s | 286 s |
| of that the DrivAer car | 38 s | 176 s |
| Poly-hexcore, all | 125 s | 198 s |
| Faces over 70° in both | 65 | 96 |

Hexcore and tetrahedra are as they were. Times differ by up to a fifth from run to run. All 80 of those meshes pass `checkMesh`, as before.

The meshers come from StokesMesh `45d73c8` (was `9ff0836`). The solvers are win.22's: gpuSimpleFoam `e50451f`, coupledSimpleFoam `44604f1`. `linearUpwindV` (gpuSimpleFoam#55) and the `realizableKE` fix (gpuSimpleFoam#56) are not in this release: they need a build on a computer with CUDA.

Known limits:

- The motorbike with ten layers keeps cells under 0.1 orthogonal quality: 0.052 at the lowest as polyhedra, 0.080 as poly-hexcore.
- The quality numbers have not been checked by a second person, and no flow was solved on the new polyhedra.

FoamWin:

- Checked natively from the ZIP: the smoke, runtime, parallel mesh (4 processes) and mesher tests; `cartesianMesh -parallel` on 4 and 6 processes against one (the same number of cells); 81 of StokesMesh's 82 feature tests (`ship_hull` needs a Linux compiler and ran in StokesMesh's CI); and `checkMesh` typed in the shell.
- Only the meshers and their library differ from win.28; every other file is the same to the byte.
- The installer was built from the same files but not run before the release.

# v14.0.0-win.28 — a mesh check that sees what a flow solver sees

New in the meshers:

- **`checkMesh` in the FoamWin shell also makes the checks a flow solver makes.** After OpenFOAM's own checks it looks at volumes and face handedness from the solver's centres, faces that wind up and down, faces that are there twice, wall distance, orthogonal quality, squish, aspect ratio and the volume ratio of neighbours, each with the place of the worst. A mesh that `checkMesh.exe` passes can fail there. `stokesmesh check --checkmesh-only` leaves them out. ([StokesMesh#79](https://github.com/dhanninacs/StokesMesh/pull/79))
- **Polyhedra are filled and repaired to pass those checks.** Before, cells at sharp edges could have faces so bent that a solver refused or patched up the mesh although `checkMesh` passed it. Face flatness is a new target, `--flatness`.
- **`stokesmesh export --fluent` keeps every body and boundary by its name.** Each body is a cell zone, a wall that two bodies share is a coupled wall, and inlets, outlets and symmetry keep their type. Before, all bodies came out as one zone, with the walls between them as interior faces and symmetry sides as walls: export such meshes again.

A made-up part (staggered fins between two plates, two bodies, 10 layers, 183,000 polyhedra, 4 cores):

| | win.27 | win.28 |
|---|---|---|
| Bent faces (flatness under 0.5) | 1,031 | 0 |
| Cells under 0.1 orthogonal quality | 8 | 0 |
| Lowest orthogonal quality | 0.015 | 0.101 |
| Mean orthogonal quality | 0.718 | 0.731 |
| Neighbours over a volume ratio of 100 | 281 | 263 |
| Faces over 70° | 18 | 26 |
| Time to fill | 18.7 s | 29.1 s |

**Filling takes longer:** over StokesMesh's 20 benchmark shapes polyhedra take 10 % more time and poly-hexcore 18 %; hexcore and tetrahedra 1 to 2 %. All 80 of those meshes pass `checkMesh`, as before.

The meshers come from StokesMesh `9ff0836` (was `defc455`). The solvers are win.22's: gpuSimpleFoam `e50451f`, coupledSimpleFoam `44604f1`. `linearUpwindV` (gpuSimpleFoam#55) and the `realizableKE` fix (gpuSimpleFoam#56) are not in this release: they need a build on a computer with CUDA.

Known limits:

- Fluent's exact rule for bent faces is not public. The check can pass a mesh in which Fluent still moves the centre of a few cells.
- The quality numbers have not been checked by a second person, and no flow was solved on the new polyhedra.

FoamWin:

- Checked natively from the ZIP: the smoke, runtime, parallel mesh (4 processes) and mesher tests; `cartesianMesh -parallel` on 4 and 6 processes against one (the same number of cells); 81 of StokesMesh's 82 feature tests (`ship_hull` needs a Linux compiler and ran in StokesMesh's CI); and `checkMesh` typed in the shell.
- Only the meshers, their library, the README and a comment in `of14-shell.ps1` differ from win.27; every other file is the same to the byte.
- The installer was built from the same files but not run before the release.
- **The `foamwin-meshing` skill** says that `checkMesh` in the shell is the stricter one.

# v14.0.0-win.27 — sound polyhedra at sharp edges, and every mesh measured

New in the meshers:

- **Polyhedra with boundary layers come out sound at sharp edges** such as fins and steps. The cells that wrap round an edge are now cut cleanly where they are made, instead of being left to the repairs. ([StokesMesh#78](https://github.com/dhanninacs/StokesMesh/pull/78))
- **Repairs aim at what flow solvers ask for:** besides non-orthogonality and skewness also the orthogonal quality (`--orthogonal-quality`) and the volume ratio of neighbours (`--volume-ratio`). ([StokesMesh#73](https://github.com/dhanninacs/StokesMesh/pull/73))
- **Every mesher ends with how the mesh stands** against those. At a terminal it asks whether to keep or improve a mesh that misses one; `--yes` or `STOKESMESH_ASK=no` turn the question off. ([StokesMesh#74](https://github.com/dhanninacs/StokesMesh/pull/74))
- **Every command and setting is documented:** [commands](https://github.com/dhanninacs/StokesMesh/blob/main/docs/COMMANDS.md), [meshDict](https://github.com/dhanninacs/StokesMesh/blob/main/docs/MESHDICT.md).

Fixed:

- Layers of `cartesianMesh`, `tetMesh` and `pMesh` folded where the row of cells on a wall was squeezed. Not when meshing over MPI.
- `surface-wrap` lost thin blades and baffles.
- `fill` left flat tetrahedra on walls that two bodies share. ([StokesMesh#77](https://github.com/dhanninacs/StokesMesh/pull/77))

A made-up part (staggered fins between two plates, two bodies, 10 layers, 183,000 polyhedra, 4 cores):

| | win.26 | win.27 |
|---|---|---|
| Time to fill | 20.1 s | 19.4 s |
| Faces over 70° | 686 | 18 |
| Worst non-orthogonality | 89.5° | 82.1° |
| Cells under 0.1 orthogonal quality | 2,562 | 8 |
| Neighbours over a volume ratio of 100 | 1,555 | 281 |

The meshers come from StokesMesh `defc455` (was `e46f390`). The solvers are win.22's: gpuSimpleFoam `e50451f`, coupledSimpleFoam `44604f1`. `linearUpwindV` (gpuSimpleFoam#55) and the `realizableKE` fix (gpuSimpleFoam#56) are not in this release: they need a build on a computer with CUDA.

FoamWin:

- Checked natively from the ZIP: the smoke, runtime, parallel mesh (4 processes) and mesher tests, `cartesianMesh -parallel` on 4 and 6 processes against one, and ten of StokesMesh's own feature tests. No flow was solved on the new polyhedra.
- Only the meshers and their library differ from win.26; every other file is win.26's to the byte.
- The installer was built from the same files but not run before the release.
- **The `foamwin-meshing` skill** says how to turn the question off in scripts.

# v14.0.0-win.26 — blade passages, pipe tees, and meshing on any number of processes

New in the mesher:

- **Blade passages and other parts that repeat:** `--same-sides a,b` for `surface-remesh` and `fill` gives the two sides the same faces, layers and all, and `pair-sides` then makes them periodic. [How](https://github.com/dhanninacs/StokesMesh/blob/main/docs/FILLING.md#one-passage-of-many).
- **Pipes that meet, in hexahedra:** `stokesmesh blocks` makes tees, laterals, crosses and headers.
- **`stokesmesh fill`:** smaller cells in a box, ball, cylinder or cone (`--finer`), other layers on each wall (`--layers-on`), and with `--square` a body may now stand on a side of the box.
- **`stokesmesh improve`** can smooth a whole mesh (`--whole`) and take out tiny edges and cells (`--small`).
- **`surfaceFeatureEdges -lines`** draws lines on a smooth surface that the cells then follow.

Fixed:

- `cartesianMesh -parallel` hung on five processes or more, and could crash on fewer.
- `cartesianMesh` could stop with a floating point exception, about one run in four on a ship's hull.
- `surface-pinch` could make a surface pass through itself.
- Repairs flattened curved walls a little, and `improve` moved periodic sides apart.
- A narrow gap between curved walls, such as a bearing's, could not be meshed from its surface.

`cartesianMesh` takes 30 s instead of 40 for 1.1 million cells on 4 cores, with the same mesh. Its log now says what is wrong with a poor mesh and which setting helps.

The meshers come from StokesMesh `e46f390` (was `6e50bf2`). The solvers are win.22's: gpuSimpleFoam `e50451f`, coupledSimpleFoam `44604f1`. `linearUpwindV` (gpuSimpleFoam#55) and the `realizableKE` fix (gpuSimpleFoam#56) are not in this release: they need a build on a computer with CUDA.

FoamWin:

- Checked natively from the ZIP: the smoke, runtime, parallel mesh and mesher tests, `cartesianMesh -parallel` on 3, 4, 5, 6 and 8 processes against one, Rotor 37 as a periodic pair, and eight of StokesMesh's own feature tests.
- The mesher test now makes two sides periodic. Only the meshers, their library and that test differ from win.25.
- `tetMesh` can now and then make a slightly different mesh when the computer is busy, as before (StokesMesh#70).
- **The `foamwin-meshing` skill** teaches AI agents the new options.

# v14.0.0-win.25 — every cell of a mesh split into eight

- **New: `stokesmesh multiply`** splits every cell of a finished mesh at its corners, a cube into eight, as many times over as you ask (`--levels`). It makes a finer mesh to compare with in seconds, layers and boundaries kept. After `decomposePar` it does one piece at a time, so only one has to fit in memory: 1.09 billion cells were made and checked that way on a laptop, in 25 minutes and 1.25 GB. [How, and its limits](https://github.com/dhanninacs/StokesMesh/blob/main/docs/SCALING.md#past-what-fits-in-memory).
- **The `foamwin-meshing` skill** teaches AI agents when to use it.

The walls keep the facets of the first mesh, so give curves enough cells before splitting. A few faces can stay wrong where the first mesh has cells that are not convex; `--check` counts them. OpenFOAM as built here counts up to about 700 million cells; it needs 64-bit labels for more.

The meshers come from StokesMesh `6e50bf2` (was `e16cdeb`). `cartesianMesh`, `tetMesh`, `pMesh` and the other cfMesh programs are unchanged. The solvers are win.22's: gpuSimpleFoam `e50451f`, coupledSimpleFoam `44604f1`. `linearUpwindV` (gpuSimpleFoam#55) and the `realizableKE` fix (gpuSimpleFoam#56) are not in this release: they need a build on a computer with CUDA.

FoamWin:

- The smoke, runtime, parallel mesh (4 processes) and mesher tests pass from the ZIP on Windows, and the import checks of the package. The mesher test now also splits a mesh and has OpenFOAM's own `checkMesh` look at it. A mesh split in four pieces passes `checkMesh -parallel`.
- Packaged on win.24's ZIP. Only `stokesmesh` and the mesher test differ; every other file is win.24's to the byte, the GPU programs among them, so their checks stand from win.22.
- The installer was built from the same files but not run before the release.

# v14.0.0-win.24 — a mesh put into another, lighter meshes for open flows

- **New: `stokesmesh insert`** puts a body that was meshed by itself, a wing or a sensor, into another mesh, moved and turned as you ask. The cells there are taken out and the gap is filled, so the result is one ordinary mesh for any solver, and the next position needs no new mesh of the body. [Guide](https://github.com/dhanninacs/StokesMesh/blob/main/docs/FILLING.md#a-mesh-put-into-another).
- **New: `stokesmesh fill --square`** brings the cubes right up to the sides of a square outer box. A ball in a large box of air took 3.9 million cells and 24 s on four slow cores, where `cartesianMesh` took 137 s for as many.
- **The `foamwin-meshing` skill** teaches AI agents both.

The meshers come from StokesMesh `e16cdeb` (was `667bb23`). `cartesianMesh`, `tetMesh`, `pMesh` and the other cfMesh programs are unchanged. The solvers are win.22's: gpuSimpleFoam `e50451f`, coupledSimpleFoam `44604f1`. `linearUpwindV` (gpuSimpleFoam#55) and the `realizableKE` fix (gpuSimpleFoam#56) are not in this release: they need a build on a computer with CUDA.

FoamWin:

- The smoke, runtime, parallel mesh (4 processes) and mesher tests pass from the ZIP on Windows, and the import checks of the package. The mesher test now also puts one mesh into another.
- Packaged on win.23's ZIP. Only `stokesmesh` and the mesher test differ; every other file is win.23's to the byte, the GPU programs among them, so their checks stand from win.22.
- The installer was built from the same files but not run before the release.

# v14.0.0-win.23 — meshers from StokesMesh, a fast checkMesh

- **The meshers now come from [StokesMesh](https://github.com/dhanninacs/StokesMesh)** (`667bb23`), our fork of cfMesh for OpenFOAM 14, instead of cfMesh-OpenFOAM13 with a patch. Programs and dictionaries keep their names. Meshes will differ from win.22's:
  - Sharp corners and edges of the part are kept. A coarse block lost 0.8 % of its volume before and under 0.001 % now.
  - 2D meshes come out the right way round, and the same case gives the same mesh every time.
  - A block of about 350,000 cells takes 25 s instead of 62 s (4 cores).
  - Exact first-layer heights (`exactFirstLayerThickness yes;`) and total thickness, cells across gaps and by curvature.
- **New: `stokesmesh`**, a tool for structured blocks, swept and 2D meshes, bodies that share their faces, repairs to meshes and STL surfaces, and exports.
- **New: a surface mesh first, then the volume** (`stokesmesh fill`): tetrahedra, polyhedra, or cubes with either, filled in from exactly the triangles you give it, on all cores, with layers. 2.3 million tetrahedra with eight layers took 20 s on four slow cores. [Guide](https://github.com/dhanninacs/StokesMesh/blob/main/docs/FILLING.md).
- **Cleaning a surface before it is meshed:** `stokesmesh surface-details` lists open holes, loose pieces, short and knife edges, cracks, thin walls and narrow gaps with their sizes and places; `surface-clean` takes them away by size.
- **`stokesmesh` says what is wrong with a mesh** (`advise`): what, how bad, where, near which wall and what to try, and how many layers each wall really has. Single cells, edges and points can be repaired at a place, and a boundary moved with the cells round it.
- **New skill for AI agents:** [`foamwin-meshing`](skills/foamwin-meshing/SKILL.md), which teaches them to mesh, read what is wrong and change it.
- **`checkMesh` is much faster.** In the FoamWin shell it now runs `stokesmesh check`: the same checks and report, on all cores. 23 million cells took 2.9 s, where OpenFOAM's own had not finished after an hour. `checkMesh.exe`, or `checkMesh` with any option but `-case`, is still OpenFOAM's.
- The default way of making boundary layers is cfMesh's own again. For blade passages tuned with win.22 or earlier, `boundaryLayerArchitecture legacyEnhanced;` inside `boundaryLayers` and `cornerSnapping damped;` in `meshDict` bring the former behaviour back. Run `stokesmesh improve` after such a mesh: on Rotor 37 it left one bad face of 5.8 million.

The solvers are win.22's: gpuSimpleFoam `e50451f`, coupledSimpleFoam `44604f1`.

FoamWin:

- The smoke, runtime, parallel mesh (4 processes) and mesher tests pass from the ZIP on Windows, and the import checks of the package.
- Packaged on win.22's ZIP. Only the 25 mesher programs, their library, `stokesmesh`, the shell, its mesh test and the README differ; every other file is win.22's to the byte, the GPU programs among them, so their checks stand from there.
- The installer was built from the same files but not run before the release.

# v14.0.0-win.22 — totalPressure on the GPU, gpuAMG by default, faster steady runs

gpuSimpleFoam [`e50451f`](https://github.com/dhanninacs/gpuSimpleFoam/commit/e50451f) (was `a3d3906`; gpuSimpleFoam#26 to #54). The first three items come from [#34](https://github.com/dhanninacs/foamWin/issues/34), with thanks to @kastnerp:

- **`totalPressure` on `p`** in gpuSimpleFoam and gpuPimpleFoam, so OpenFOAM's `windAroundBuildings` runs unmodified. `pressureInletOutletVelocity` on `U` is now OpenFOAM's own form; it was approximated by zero velocity on inflow, so results change where such a patch has backflow. On that case (185k cells, 30 iterations, tight tolerances) U and p are within 1e-10 of `foamRun`'s range. Not available in the coupled mode.
- **gpuAMG is the default pressure solver** of gpuSimpleFoam and gpuPimpleFoam. It was faster than AmgX on every steady case measured. `gpuAMG no;` in the `p` dictionary keeps AmgX.
- **Fixed:** with AmgX, a run could stall and diverge when its multigrid hierarchy was reused for too long. p now moves to gpuAMG, with a warning, where AmgX fails.
- **Faster:** on `windAroundBuildings` (400 iterations, gpuAMG, RTX 4000 Ada, natively on Windows) the time loop takes 3.47 s, against 3.64 s with win.21.
- **SIMPLEC** (`SIMPLE { consistent yes; }`) in gpuSimpleFoam.
- k and epsilon go to BiCGStab where their Jacobi sweeps diverge, instead of stopping the run on a floating-point exception. A run whose fields stop being finite ends with the cause.
- **Fixed:** `limitedLinear` on uniform starting fields, `kOmegaSST`'s nut on the boundary and k's bounding in 2D, the first `backward` step of a restart, `slip` on wall patches, and the small constants in `ddtCorr` and the gradient limiter, all now as in OpenFOAM.

coupledSimpleFoam is unchanged (`44604f1`).

FoamWin:

- All twelve checks of `scripts/check-gpu.ps1` pass natively from the ZIP (RTX 4000 Ada), every control failing as it must.
- The smoke, runtime and mesh tests pass from the ZIP.
- Only the GPU solvers changed: every other program and library is win.21's.

# v14.0.0-win.21 — gpuPimpleFoam: transient incompressible flow on the GPU

gpuSimpleFoam [`a3d3906`](https://github.com/dhanninacs/gpuSimpleFoam/commit/a3d3906) (was `9bb4bc2`; gpuSimpleFoam#21 to #25):

- **gpuPimpleFoam**: transient incompressible flow with every time step on the GPU (`bin/amgx/gpuPimpleFoam.exe`, the shell function `gpuPimpleFoam`). It is OpenFOAM's `incompressibleFluid` with one outer corrector (PISO): `Euler` or `backward`, fixed or `maxCo`-controlled steps, laminar, `kEpsilon`, `realizableKE` or `kOmegaSST`, fixed values that vary in time, and restarts from its own or `foamRun`'s fields. It shares gpuSimpleFoam's front end and `gpuSimple.dll`. On Linux it agrees with `foamRun` on OpenFOAM's cavity, pitzDaily and pitzDailyPulse within 1e-10 of each field's range, step for step; on a 2.1M-cell transient cavity a step took 0.26 s on an RTX 4000 Ada.
- gpuSimpleFoam's steady results are unchanged: its kernels were split into headers (gpuSimpleFoam#21), and OpenFOAM's pitzDaily gives the same fields to the last digit.

coupledSimpleFoam is unchanged (`44604f1`).

FoamWin:

- All twelve checks of `scripts/check-gpu.ps1` pass natively on this build (RTX 4000 Ada), every control failing as it must. Checks 11 and 12 are new: gpuPimpleFoam against `foamRun` on a transient cavity, within 5.5e-12 (`Euler`) and 7.1e-12 (`backward`).
- The smoke and runtime tests pass from the ZIP.

# v14.0.0-win.20 — transient runs with several fluid regions; cheaper monitors and faster parallel gpuAMG on the GPU

coupledSimpleFoam [`44604f1`](https://github.com/dhanninacs/coupledSimpleFoam/commit/44604f1) (was `aa7aa44`; coupledSimpleFoam#28, #29):

- **Transient runs with several fluid regions**: each time step solves the flow of every fluid, then the temperature of all regions as one system, serial or `-parallel`. New tutorial `transientTwoFluids`, a small counter-flow exchanger: every region's mean temperature is within 0.02 K of `foamMultiRun` at a ten times smaller step. On a 124k-cell shell-and-tube case it was slower than `foamMultiRun`. Each time step is solved with the case's ordinary settings; `Final` entries are not read.
- **Fixed:** a conjugate run whose solid uses an `uncorrected` or `orthogonal` Laplacian aborted in the temperature solve.

gpuSimpleFoam [`9bb4bc2`](https://github.com/dhanninacs/gpuSimpleFoam/commit/9bb4bc2) (was `c3c64eb`; gpuSimpleFoam#19, #20):

- **Function objects cost less.** Fields are copied back from the GPU only on iterations where a function object reads them, instead of every iteration. On the 185k-cell wind case (RTX 4000 Ada, Linux) an iteration with `residuals` and `stopAtFile` went from 18.9 to 15.4 ms, the time without any, and with two monitors every 50 iterations from 20.7 to 17.2 ms. Monitors that run every iteration cost what they did.
- **Fixed:** a run in the coupled mode ignored `stopAtFile` and the like and went on to `nOuterIterations`. It now stops on the iteration asked for and writes it.
- **`solver gpuAMG;` under `-parallel`** assembles the matrix on the GPU, as it does in serial. At 1M cells a pressure solve took 39 ms instead of 52 on 4 ranks (Linux); a whole `foamRun` step, mostly CPU work, gains about 3%.

FoamWin:

- All ten checks of `scripts/check-gpu.ps1` pass natively on this build (RTX 4000 Ada), every control failing as it must.
- Natively from the ZIP, and failing in win.19: `transientTwoFluids` on 1 and 3 MS-MPI ranks, `cyclicConjugate` with an uncorrected solid Laplacian (CPU and AmgX builds), and `stopAtFile` in gpuSimpleFoam's coupled mode.

# v14.0.0-win.19 — coupledSimpleFoam: several fluid regions on one rank

coupledSimpleFoam [`aa7aa44`](https://github.com/dhanninacs/coupledSimpleFoam/commit/aa7aa44) (was `a598abc`; coupledSimpleFoam#27):

- **Fixed:** a `foamMultiRun` case with several fluid regions, run on one rank with the PETSc build (`bin/msmpi`, which FoamWin uses whenever MS-MPI is installed), stopped in the second fluid's solve at "Attempting to use an MPI routine after finalizing MPI": the first fluid's solver finalised PETSc, and with it the MPI that PETSc had started. PETSc is now held for the whole multi-fluid solve, and the log says so ("PETSc (when built in) held for every fluid region"). Runs under `-parallel` were not affected. Found running OpenFOAM's shell-and-tube heat exchanger through Stokes.

gpuSimpleFoam is unchanged (`c3c64eb`).

# v14.0.0-win.18 — coupledSimpleFoam for clusters, multi-region CHT and transients; gpuSimpleFoam's coupled mode on the GPU

coupledSimpleFoam [`a598abc`](https://github.com/dhanninacs/coupledSimpleFoam/commit/a598abc) (was `5a47b49`; roadmap Phases 4 and 5):

- **`foamMultiRun` cases run unchanged**, with any number of fluid and solid regions: properties, `coupledTemperature` interfaces and solid `heatSource` terms are read from the case. On OpenFOAM's 3-region `heatedDuct` it converges in 15 outer iterations, 15× faster than steady `foamMultiRun` serially and 10× on 8 ranks, balancing the heater's 525 W. Each fluid writes `phi` as a mass flux and a turbulent one writes `alphat`, so `wallHeatFlux` and a `foamMultiRun` restart read the results.
- **Conjugate heat transfer under `-parallel`**, each region decomposed on its own, and the temperature system through PETSc with hypre BoomerAMG instead of Eigen's ILUT (12× faster on one core).
- **blockAMG**, a CPU block aggregation AMG for the coupled p-U system (`preconditioner blockAMG;`), and **settings chosen from the case** when `COUPLED` leaves them out: a 512k-cell cavity on 8 ranks took 62 s, 3.5× faster than `foamRun`. Pseudo-time damping no longer changes the converged answer.
- **Transient mode** (`transient yes;`): Euler or `backward`, `nOuterCorrectors`, RAS turbulence, energy, OpenFOAM's `ddtCorr`, and transient conjugate heat transfer (within 0.017 K of `foamMultiRun` on `heatedDuct`). New tutorial `cylinderTurek` (Schäfer–Turek 2D-2: St 0.2977, Cd max 3.211). Several fluid regions are steady-only for now.
- Each MPI rank starts its share of the processors as OpenMP threads when `OMP_NUM_THREADS` is unset, instead of one per hardware thread of the machine; a serial run picks the direct solver only for tiny meshes.

gpuSimpleFoam [`c3c64eb`](https://github.com/dhanninacs/gpuSimpleFoam/commit/c3c64eb) (was `371bde6`; roadmap Phase 3):

- **coupledSimpleFoam cases on the GPU**: a `COUPLED` dictionary in `fvSolution` switches gpuSimpleFoam to the coupled p-U method with the whole outer iteration on the GPU, solved by a GPU block AMG (gpuAMG) instead of AmgX. Linear solves are 5–10× faster than AmgX and whole runs 2–4×; the hierarchy is reused for 30 solves.
- Porosity, `limitMag`, translational cyclic patches, kOmegaSST, pseudo-time damping, energy and **conjugate heat transfer on the GPU**, including `foamMultiRun` cases with several fluid regions: OpenFOAM's `shellAndTubeHeatExchanger` (1.13M cells) gives the same 10,626 W as coupledSimpleFoam on 8 cores, in 713 s against 1110 s.
- Every coupledSimpleFoam tutorial passes its own checks on the GPU.

FoamWin:

- `scripts/check-gpu.ps1` gains check 10, gpuSimpleFoam's coupled mode against coupledSimpleFoam's CPU build (1.0e-13). Check 1 removes the fixture's `COUPLED` dictionary, which now switches gpuSimpleFoam to the coupled mode, and check 5 runs a fixed 40 outer iterations: stopping on residuals let the two builds stop one iteration apart. All ten checks pass natively on this release (RTX 4000 Ada), every control failing as it must.
- Natively from the ZIP: coupledSimpleFoam's PETSc build reproduces the `heatedDuct` reference (16 iterations, wall heat flux 1.79445532631) and its Eigen build and gpuSimpleFoam's coupled mode agree with it to 2.6e-6; OpenFOAM's 3-region `heatedDuct` converges in 15 iterations serially, on 4 MS-MPI ranks and on the GPU, each balancing the heater's 525 W.

# v14.0.0-win.17 — gpuAMG: FoamWin's own GPU pressure solver, in gpuSimpleFoam and as `solver gpuAMG;` for any solver

gpuSimpleFoam [`371bde6`](https://github.com/dhanninacs/gpuSimpleFoam/commit/371bde6) (was `d88c7ae`; gpuSimpleFoam#7, #8, #9):

- **gpuAMG**, an aggregation-AMG preconditioned conjugate-gradient solver written for this project: the multigrid cycle runs in single precision inside a double-precision CG, the CG loop runs on the GPU as a CUDA graph, and the hierarchy is reused while the mesh does not change. It is aimed at cards with slow double precision, where AmgX is weakest.
- **In gpuSimpleFoam**, opt-in with `gpuAMG yes;` in the `p` solver dictionary. On an RTX 4000 Ada its pressure solves are 1.5–4× faster than AmgX's from 185k to 4.1M cells; the 185k-cell wind case runs 3000 iterations in 34 s instead of 61 s. AmgX stays the default.
- **`solver gpuAMG;` for any solver** (`bin/amgx/libgpuAMGSolvers.dll`): load `libs ("libgpuAMGSolvers.so");` and name it for symmetric equations (p, pcorr, p_rgh). Serial or `-parallel` (the ranks gather to one GPU, as `solver AmgX;` does), with processor and cyclic patches. Asymmetric equations are refused by OpenFOAM's own solver selection.
  - Matches GAMG to 1e-11..1e-13 on cavity, pitzDaily and channel395, serial and on 4 ranks.
  - In `foamRun` it is 7–34 % faster per step than `solver AmgX;` at 1–1.7M cells, with a third of the iterations.
  - `gpuAMGKeepWarm` (seconds, default 10) keeps the GPU at working clocks between solves; without it the card drops to idle clocks while OpenFOAM assembles, and a 1.7M-cell solve took 4× longer. `gpuAMGKeepWarm 0;` turns it off. `gpuAMGTiming yes` prints the milliseconds of each phase.

FoamWin:

- `scripts/check-gpu.ps1` gains checks 8 and 9: `solver gpuAMG` against GAMG on the transient cavity, serial and on 2 MS-MPI ranks, each with a control that must fail.
- The GPU skill describes `solver gpuAMG;`, and no longer says `solver AmgX;` is serial only (it runs under `-parallel` since win.16).

# v14.0.0-win.16 — `solver AmgX;` under -parallel; coupled AmgX smoother fallback; gpuSimpleFoam support matrix; GPU checks and benchmarks

coupledSimpleFoam [`5a47b49`](https://github.com/dhanninacs/coupledSimpleFoam/commit/5a47b49) (was `87898ee`).

The coupled GPU solve no longer stalls or diverges with its default smoother (coupledSimpleFoam#13):

- Multicolour Gauss-Seidel, the default since win.10 (#4), stalled at `maxLinearIter` on a closed 3D cavity from 262k cells up and sometimes diverged. The `porousBlockage` and `stripChannel` tutorials with `linearSolver AmgX` failed with it.
- A coupled solve that does not converge, or returns a non-finite solution, is now repeated with the other smoother (GS → DILU, or DILU → GS), which the rest of the run uses; the log says so.
- Naming `amgxSmoother` or `amgxConfig` in `COUPLED` turns this off, as does `amgxFallback no`.
- With it, the 1M-cell cavity converged in 10 outer iterations, and both tutorials match their `SparseLU` references.

For `libs ("libamgxSolvers.so"); solver AmgX;`:

- **Runs under `-parallel`** (#3, coupledSimpleFoam#10): each MS-MPI rank sends its rows to the master rank, which solves the whole matrix on one GPU and sends each rank its part back. Processor and cyclic patches are handled, adaptive refinement too, and no MPI-aware AmgX is needed. On the same decomposition the answer matches GAMG to 1e-11 or better. Gathering costs 3–13 ms per solve; the rest is AmgX.
- **Faster default for symmetric matrices** (coupledSimpleFoam#11): pressure and `pcorr` now use PCG with L1-Jacobi, asymmetric matrices keep PBiCGStab with Gauss-Seidel. About twice as fast per solve on the cases measured, with the same answers. `amgxSolver` and `amgxSmoother` still override it, and the log names the recipe once per field.
- `amgxTiming yes` prints the milliseconds of each phase of a solve.

gpuSimpleFoam [`d88c7ae`](https://github.com/dhanninacs/gpuSimpleFoam/commit/d88c7ae) (was `c79e9ae`; gpuSimpleFoam#5):

- A **support matrix** in its README: solver, turbulence models, patch types, schemes, `fvModels`/`fvConstraints`, function objects, and each field's boundary conditions.
- Start-up **notices** for what a run does differently from `foamRun`: `[approximated]` (the linear solvers are always AmgX and Jacobi sweeps), `[ignored]` (`nCorrectors` other than 1, `momentumPredictor no`, `minIter`, `residualControl` entries that match no solved field), `[unread]` (any other `SIMPLE` entry, so a typo shows). A refusal names the patch.
- **Fixed: `pRefPoint` was ignored** and the pressure reference fell on cell 0, which shifted p by a constant on closed domains (1.3 % of its range on a cavity). It is now read as `foamRun` does, and a closed domain with no reference stops with `foamRun`'s error.

FoamWin:

- `scripts/check-gpu.ps1` (#12): seven GPU regression checks against CPU OpenFOAM, cell by cell, each with a control that must fail. All seven pass natively on this release (RTX 4000 Ada), every control failing as it must: gpuSimpleFoam agrees with `foamRun` to 1.5e-12 (laminar) and 2.6e-10 (kEpsilon), the GPU coupled and conjugate solves with the CPU ones to 6.5e-15 and 2.1e-9, and `solver AmgX;` with GAMG to 2.7e-12 serial and 2.0e-12 on 2 ranks.
- `scripts/bench-gpu.ps1` (#13): GPU solvers against `foamRun` on MS-MPI ranks, from 33k cells up, with the crossover size. On this release, an RTX 4000 Ada against an i9-13900 on 10 ranks: gpuSimpleFoam converged a steady cavity 1.6× faster at 33k cells and 12.6× at 1M; coupledSimpleFoamAmgX broke even at 262k and was 11.6× faster at 1M; `solver AmgX;` on 10 ranks is slower than GAMG below 1M cells and 1.8× faster at 1M. [Full results](docs/benchmarks/win16-rtx4000ada.md).
- Continuous integration (#11): every pull request cross-builds OpenFOAM, packages it, validates the DLL imports and the Terminal-Server flag, and uploads the ZIP.
- [ROADMAP.md](ROADMAP.md).

# v14.0.0-win.15 — gpuSimpleFoam runs controlDict function objects

gpuSimpleFoam [`c79e9ae`](https://github.com/dhanninacs/gpuSimpleFoam/commit/c79e9ae) (was `2c748dd`; gpuSimpleFoam#1, from @kastnerp):

- `controlDict` function objects see the current fields: when any are loaded, U, p, k, epsilon and nut are copied back from the GPU every iteration, so `probes`, `volFieldValue`, `forces` and the like no longer read the fields of the last write.
- The `residuals` function object records the GPU initial residuals of U, p, k and epsilon instead of `N/A`.
- A converged run executes its function objects once more and calls their `end()`, so write-time objects such as `yPlus` also report the converged state, and the final time is written once.
- Without function objects nothing changes. Checked on an RTX 4000 Ada on `windAroundBuildingsPorous`: solver output is identical line for line, and `residuals` + `volFieldValue` + `yPlus` cost about 6 ms per iteration (5.3 s against 5.0 s for 60 iterations).
- Only the front end changed; `gpuSimple.dll` is the win.14 build.

# v14.0.0-win.14 — gpuSimpleFoam runs stock Eddy3D wind cases; transient coupled prototype

gpuSimpleFoam [`2c748dd`](https://github.com/dhanninacs/gpuSimpleFoam/commit/2c748dd) (was `3aa35a2`):

- `gpuSimpleFoam` now runs a stock Eddy3D wind case (#6):
  - the rough-ground `nutAtmosphericBoundaryLayerWallFunction` (`z0` from `atmosphericBoundaryLayerProperties`) and the `atmosphericBoundaryLayerVelocity` / `...TurbulentKineticEnergy` / `...TurbulentEpsilon` inlet conditions;
  - `nutUSpaldingWallFunction`, `nutkRoughWallFunction` (sand-grain `Ks`/`Cs`, e.g. Eddy3D terrain roughness zones) and RAS `realizableKE`;
  - `slip` patches;
  - `bounded Gauss upwind` convection for k and epsilon, alongside `bounded Gauss limitedLinear`;
  - `Gauss linear limited <coefficient>` Laplacians;
  - several `porosityForce` models, one per tree or zone, and the `porosityForceCoeffs` coefficients form that Eddy3D writes;
  - one `limitMag` `fvConstraint` on U;
  - OpenFOAM's `fvConstraints` library is loaded so the momentum transport model can construct a case's `limitMag` constraint (the solver applies it on the GPU itself);
  - `SIMPLE::nCorrectors` is reported at start-up instead of being ignored silently;
  - each patch's U, p, k, epsilon and nut conditions are listed in the start-up log (#10);
  - `amgxAdaptiveSetup` / `amgxAdaptFactor` rebuild the pressure hierarchy early when a pass needs several times its post-setup iterations.
- Still refused by name: other `fvConstraints`, other RAS models, transient runs.
- The front end now links OpenFOAM's `atmosphericModels`; `scripts/build-gpusimple.sh` builds that library when the cross-build has not.
- Checked on an RTX 4000 Ada (#10): the Eddy3D `merry` case (realizableKE, Spalding, `limited 0.5`, a porous tree, `limitMag`) matches `foamRun` (U within 0.016 %, k/epsilon/nut within 0.03 %); `windAroundBuildingsPorous` matches win.13 and is 6-9 % faster; the adaptive AmgX setup is 16-17 % faster than the default on both Eddy3D cases.

coupledSimpleFoam [`87898ee`](https://github.com/dhanninacs/coupledSimpleFoam/commit/87898ee) (was `d1a8810`):

- `controlDict` function objects run every outer iteration, and the `residuals` function object records the coupled p-U residuals (coupledSimpleFoam#7, from @kastnerp).
- Conjugate runs report the temperature periodicity across cyclic pairs; new `cyclicConjugate` tutorial (coupledSimpleFoam#8, for coupledSimpleFoam#1).
- `COUPLED { transient yes; }`: a first-order (implicit Euler) transient p-U mode, laminar only (#3). Within 1.1e-2 of `foamRun` PISO on the Re 100 cavity at the same time step; coupledSimpleFoam `doc/USAGE.md` 4.9 has the measurements and limits.

# v14.0.0-win.13 — gpuSimpleFoam: the whole SIMPLE iteration on the GPU

- New: `gpuSimpleFoam` (`bin/amgx/gpuSimpleFoam.exe` with `gpuSimple.dll`), from [gpuSimpleFoam](https://github.com/dhanninacs/gpuSimpleFoam) at `3aa35a2`. It is `foamRun -solver incompressibleFluid` for steady cases, with the whole outer iteration on one NVIDIA GPU (#6):
  - momentum, pressure (AmgX), the corrections, k and epsilon, and the residuals all run on the GPU;
  - scope: laminar or RAS `kEpsilon` with the standard wall functions, `porosityForce` (`DarcyForchheimer`), `inletOutlet` and `symmetry`, and `cellLimited` gradients;
  - it reads the case's own `fvSchemes` / `fvSolution` and refuses by name anything it does not implement.
  - Start it from the shell as `gpuSimpleFoam`, in a `foamRun` case.
- Results on OpenFOAM's `windAroundBuildings` with a porous vegetation zone (185k cells, kEpsilon), RTX 4000 Ada:
  - 0.017 s per iteration: 3000 iterations in 51 s natively on Windows;
  - `foamRun` takes 247 s on 10 MPI ranks for the same iterations, and 0.32 s per iteration serially;
  - it reaches `foamRun`'s residual plateau in about 6 s, against about 51 s for coupledSimpleFoam AmgX with the `pseudoCo 5` recipe;
  - same residual history and fields as `foamRun`, and to about 1e-10 when both solve tightly.
- Build: `scripts/build-gpusimple.ps1` (nvcc + MSVC, on Windows) for `gpuSimple.dll`, then `scripts/build-gpusimple.sh` (MinGW) for the front end.

# v14.0.0-win.12 — faster GPU solver, outdoor wind recipe

- coupledSimpleFoam's GPU build is faster and converges on outdoor wind cases (#6).
  - `relTolReduction` (new, AmgX): each AmgX solve cuts its own initial residual by that factor, with `relTol` as a floor against |b|. `relTolReduction 0.1` nearly halves the time per outer iteration on a damped run, with the same residual history.
  - The coupled assembly fills its matrix in parallel and a serial run's residuals read the matrix once, with the matrix unchanged bit for bit: 0.566 to 0.509 s per outer iteration on a 185k-cell RANS case.
  - External RANS (wind around buildings) needs `pseudoCo 5`, not the default 200 or 50: the level where the outer iteration stalls follows `pseudoCo`, on the CPU builds too. With `pseudoCo 5` and `relTolReduction 0.1` the GPU build reached `foamRun`'s residual plateau on `windAroundBuildings` with a porous vegetation zone in about 51 s against `foamRun`'s 81 s, with the same fields; coupledSimpleFoam's `doc/USAGE.md` section 4.8 has the recipe.
  - The AmgX backend accepts any block size, not only the 4x4 pressure-velocity blocks.
- All three coupledSimpleFoam builds come from coupledSimpleFoam `main` at `d1a8810` (coupledSimpleFoam#5 and #6).

# v14.0.0-win.11 — fvModels in the coupled solver, faster conjugate assembly

- coupledSimpleFoam applies `constant/fvModels` and `system/fvConstraints` (#6): porous zones (`porosityForce`) and other momentum sources go into the coupled momentum rows, as `foamRun -solver incompressibleFluid` applies them, on the CPU, MS-MPI and AmgX builds. Before, a laminar case ignored them and a RAS case could stop with "Unknown model type porosityForce". `limitMag` on `U` is also applied as an implicit drag (`limitMagImplicit`, `limitMagGain`), so an active limit no longer stops the outer iterations from converging. A case without these files gives the same answer as before, bit for bit.
- Faster host side of the conjugate temperature solve: the values go straight into the CSR array and the solids' constant coefficients are kept, with the matrix unchanged bit for bit (0.32 to 0.24 s per outer iteration on a 2 M-cell conjugate duct). `COUPLED/timing` adds a `conjugate timing:` line, and `conjugateRelTol` optionally loosens the conjugate solve per outer iteration.
- All three coupledSimpleFoam builds come from coupledSimpleFoam `main` at `3ba4712` (coupledSimpleFoam#3 and #4).

# v14.0.0-win.10 — robust AmgX smoother, CUDA from pip, GPU in of14-env

- The AmgX solves use a multicolour Gauss-Seidel smoother by default (`amgxSmoother GS`; `DILU` restores the earlier one) for the coupled system, `solver AmgX;` and the conjugate temperature (#4). It converged a stretched (aspect ratio ~10) micro-channel conjugate case on which the earlier smoother diverged; on the isotropic benchmarks it costs 5-10 % with the same iteration counts and answers.
- A linear solve that returns NaN now stops the run at once with what to try, instead of failing later with `AmgX solver_resetup failed: Internal error` (#4). `amgxConfig` (a whole AmgX configuration) is documented in the GPU skill and coupledSimpleFoam's `doc/GPU-AMGX.md`.
- `amgxPrecision mixed` is refused with a message: AmgX 2.5's mixed mode failed inside AmgX on every case tried (#3).
- The CUDA 12 runtime can come from several folders: `FOAMWIN_CUDA_BIN` (`;`-separated, used before `CUDA_PATH`) takes, for example, the bin folders of the `nvidia-*-cu12` pip wheels, which need no administrator (#5). `Get-FoamWinCudaBin` returns every such folder once cuBLAS, cuSPARSE and cuSOLVER are all found.
- `of14-env.ps1 -Gpu` returns the PATH with `bin/amgx` and the CUDA folders, and every call reports a `gpu` block (`available`, `executable`, `library`, `cudaBin`) (#5).
- All three coupledSimpleFoam builds come from coupledSimpleFoam `main` at `1a759b4`.

# v14.0.0-win.9 — AmgX for any solver: transient GPU pressure, through mesh changes

- Ship `bin/amgx/libamgxSolvers.dll`, coupledSimpleFoam's AmgX scalar solver as a library any solver can load (#3): `libs ("libamgxSolvers.so");` in `controlDict` and `solver AmgX;` for an equation in `fvSolution`, for example `p`, `pFinal` and `pcorr` in a transient `foamRun -solver incompressibleFluid` run. `of14-shell.ps1` puts `bin/amgx` and the CUDA Toolkit's `bin` at the end of PATH when both are present, so the library loads; `coupledSimpleFoam` remains the CPU build.
  - It follows topology changes: with the `refiner` (adaptive mesh refinement) the field's matrix pattern and GPU handles are rebuilt after each change. A 3D lid-driven cavity refined and unrefined five times solved `p` and `pcorr` on AmgX throughout.
  - Each field's AmgX solver is kept between time steps (refreshed on the new coefficients, rebuilt every `amgxSetupInterval` solves, default 10).
  - It pays off on large meshes only: every GPU solve has a fixed latency. On the 5,388-cell Re 100 cylinder tutorial AmgX pressure gives the same drag as PCG but runs about 9x slower than PCG on one core.
  - Serial runs only, and no cyclic or processor interfaces.
- coupledSimpleFoam prints a `cyclic flux check` after a run: for each cyclic pair, the net flux and the largest mismatch between the two sides' face fluxes (coupledSimpleFoam#1).
- All three coupledSimpleFoam builds come from coupledSimpleFoam `main` at `02b43fd`.

# v14.0.0-win.8 — GPU over Remote Desktop, conjugate heat transfer on the CPU

- The CPU coupled solver's `linearSolver BiCGSTAB` (Eigen) is about 10x faster on large cases: its preconditioner is kept between outer iterations (`pcReuseInterval`), it follows `adaptiveTolerance`, its matrix-vector products use all OpenMP threads, and the IncompleteLUT defaults are lighter (`fillFactor 5`, `dropTolerance 1e-4`). An 80k-cell conjugate case went from about 15 min to 82 s with the same answer.
- coupledSimpleFoam's convergence test no longer stalls on a velocity component that carries next to none of the flow (the cross-stream velocity of a periodic or symmetric case): its residual stayed O(1) on round-off, so `residualControl` never fired. `COUPLED/residualFloor` (default 1e-3) floors each component's normalisation; the solution itself is unchanged.
- Every executable is Terminal-Server aware (`IMAGE_DLLCHARACTERISTICS_TERMINAL_SERVER_AWARE`). Without the flag, Windows Server runs a program in a Remote Desktop session in a compatibility mode in which NVIDIA's driver faulted in `cuInit` for every MinGW-built program, so the GPU solver crashed at start-up on Windows Server over RDP (#1; found with the probes on the issue). The wmake rules link executables with `--tsaware`; `make-installer.sh` also marks every packaged executable (`scripts/set-tsaware.py`), and the import check refuses one without the flag.
- Cyclic patches inside a region are coupled in the conjugate temperature system, as in the p-U system; before, a periodic unit cell was adiabatic on its cyclic sides for T (coupledSimpleFoam #1). Other coupled patch types stop a conjugate run with an error.
- All three coupledSimpleFoam builds (`bin`, `bin/msmpi`, `bin/amgx`) are built from one commit, coupledSimpleFoam `feat/amgx-backend` at `a224afa`, so the CPU builds take `-region` and run conjugate cases with `conjugateSolver Eigen` without CUDA (#2). Conjugate cases run serially; the coupled p-U system can still use PETSc on one rank.
- Fix a crash in the first conjugate energy solve with `conjugateSolver Eigen`: the matrix given to Eigen's BiCGSTAB was a temporary that was freed before the solve (#2).
- The GPU build starts CUDA (through AmgX) first thing in `main`, before OpenFOAM's start-up, instead of at the first linear solve; `COUPLED_AMGX_LAZY=1` restores the old order. This alone did not fix the `cuInit` crash (#1); the Terminal-Server flag below did.
- `build-coupled.sh` replaces Visual Studio's read-only C++ runtime files in `bin/amgx` on a rebuild instead of failing.

# v14.0.0-win.7 — coupledSimpleFoam on an NVIDIA GPU

- Ship coupledSimpleFoam's GPU build as `bin/amgx/coupledSimpleFoam.exe`, from its `feat/amgx-backend` branch at `173f8bc`, beside NVIDIA AmgX 2.5.0 (`amgxsh.dll`, BSD-3-Clause) and MSVC's C++ runtime. It solves the coupled pressure-velocity system as one 4×4 block matrix with AmgX's aggregation AMG (`COUPLED { linearSolver AmgX; }`), any scalar equation with `solver AmgX;`, and, in its conjugate mode (`COUPLED { solidRegions (...); rhoCp ...; }`, run with `-region <fluid>`), the temperature of the fluid and every solid as one system. Natively on an RTX 4000 Ada against an i9-13900, public 2.1M-cell cases: an isothermal square duct in 45.8 s against 166.9 s for the coupled CPU solver on 10 MS-MPI ranks (3.6×) and 904.3 s for `foamRun incompressibleFluid` (19.7×); a heated duct in 73.3 s against 245.8 s (3.4×) and 1710.9 s for `foamRun fluid` (23.3×); a conjugate duct in 33.7 s against 474.8 s for `foamMultiRun` (14.1×), with the same answers.
- `of14-shell.ps1` adds the `coupledSimpleFoamAmgX` command, which runs the GPU build with the CUDA Toolkit's `bin` (found through `CUDA_PATH`) on its PATH. The GPU build stays off the shell's PATH, so `coupledSimpleFoam` is still the CPU build. cuBLAS, cuSPARSE and cuSOLVER come from the user's CUDA Toolkit 12 and are not shipped.
- AmgX is built for compute capabilities 7.5, 8.0, 8.6, 8.9 and 12.0 (Turing, Ampere, Ada, Blackwell workstation cards).
- Add `scripts/build-amgx.ps1`, which builds AmgX's `amgxsh.dll` natively with Visual Studio 2022 and the CUDA Toolkit, and an AmgX stage in `scripts/build-coupled.sh` (`AMGX_WINDOWS_BUILD`, `AMGX_INCLUDE`, `MSVC_RUNTIME_DIR`). `make-installer.sh` ships AmgX's license and NOTICES in `runtime-licenses/amgx` and refuses a GPU build without them. The import check resolves `bin/amgx` on its own and treats the CUDA libraries as the toolkit's.
- Add Agent Skills in `skills/` for running FoamWin from an AI coding agent: `foamwin-cpu-solvers` (shell, meshing, `foamRun`/`foamMultiRun`, Microsoft MPI), `foamwin-coupled-solver` (coupledSimpleFoam with Eigen or PETSc) and `foamwin-gpu-solver` (coupledSimpleFoamAmgX, including conjugate heat transfer). `docs/llms.txt` and the Windows README describe the coupled and GPU solvers.

# v14.0.0-win.6 — Parallel coupled solver and native speed

- Native runs are as fast as OpenFOAM 14 on WSL on the same machine: 3–4% faster on one core and 5–7% slower on 16 MPI ranks, against 43–67% and 21–51% slower before. Measured on an i9-13900 with the `pitzDailySteady` tutorial refined to 196k cells and a 343k-cell steady 3D lid-driven cavity, three interleaved runs each, with residuals identical to WSL's in every run. Four changes:
  - **Large heap blocks are reused.** The C runtime (`msvcrt`) hands every block above its heap threshold back to Windows, so each temporary field was faulted in and zeroed page by page again: 13× the page faults and 6× the kernel time of the Linux run. `libOpenFOAM` now replaces `operator new`/`delete` (`src/OSspecific/MSwindows/largeBlockCache.C`) and keeps freed blocks of 64 KiB and more, up to 1 GiB, for reuse. Every block is still a plain `malloc` block, so memory still passes safely between these operators and `libstdc++` or `free()`.
  - **Solver processes opt out of power throttling.** Windows 11 runs windowless processes, as every `mpiexec` rank is, at EcoQoS: lower clocks and the efficiency cores of a hybrid CPU. `processQoS.C` asks for full speed when `libOpenFOAM` loads; an 8-rank run got 25% faster.
  - **Medium MPI messages are split to fit MS-MPI's shared-memory slots.** MS-MPI copies a message larger than one 4 KiB slot with `ReadProcessMemory`, which costs 20–30 µs on some Windows installations whatever the size, against under 1 µs for a message that fits. `Pstream/mpi` now sends a message of 4080 bytes to 128 KiB as 4080-byte pieces ended by a shorter one, and waits for, tests and resets their requests with the message's own. Larger messages go whole, so gathers do not flood the receiver's queue. `FOAM_MPI_CHUNK_SIZE` (0 turns it off) and `FOAM_MPI_CHUNK_MAX` tune it; they must be the same on every rank, as they are when set before `mpiexec`.
  - The MinGW build uses `-O3`, as the Linux build does (1–2.5%).

- Ship coupledSimpleFoam's PETSc backend as `bin/msmpi/coupledSimpleFoam.exe`, used in place of the serial build when Microsoft MPI is installed, so coupled runs go parallel natively. The new `scripts/build-petsc.sh` cross-builds a static PETSc with hypre and a C BLAS/LAPACK against the Microsoft MPI SDK (unpacked with `msiextract`), and `scripts/build-coupled.sh` builds the PETSc variant when given `PETSC_DIR`. A 1M-cell laminar square duct on 6 ranks converged in 16 iterations and 77 s natively against 70 s on WSL, with the same friction factor.
- The packages carry the license texts of Eigen, PETSc, hypre and the reference BLAS/LAPACK in `runtime-licenses`, and `make-installer.sh` refuses to package a coupledSimpleFoam build without them. The import check follows `bin/msmpi` first for the Microsoft MPI backend, so it now checks the PETSc build too.
- `decomposePar` and `reconstructPar` load the generic patch-field libraries themselves on Windows, where the PE linker drops an unreferenced import. A case with a patch type from a library they had not loaded (`nutkWallFunction` in the kEpsilon cavity, `alphatJayatillekeWallFunction`, `v2WallFunction`) stopped at "Unknown patchField type" unless `-libs` was given.
- `-libs` and `FOAM_LIBS` accept bare words, `'(lib1.dll lib2.dll)'` or a single `lib.dll`, as well as quoted names. PowerShell and MS-MPI's `mpiexec` strip the inner quotes, so every `-libs` given from either failed with "wrong token type - expected string".
- `stopAtWriteNowSignal` now stops the run on Windows. Its handler was `sigWriteNow`'s, so Ctrl+Break with the switch set to 21 did not write and stop: the run died without writing.
- The repository's 101 symlinks are regular copies of their targets. A Windows checkout made them empty files, and some are read at run time (`etc/caseDicts/postProcessing`, the dynamic-code thermo templates, test inputs).
- Add `scripts/test-windows-fixes.ps1`, which checks the three fixes above on an installed runtime.
- Ship `coupledSimpleFoam` (serial, Eigen backend), cross-built by the new `scripts/build-coupled.sh` from coupledSimpleFoam at `c2ca076`. Its `heatedDuct` tutorial matches the Linux build exactly, and Stokes' `coupled.simple` engine now runs natively on Windows. The PETSc backend for parallel runs is not built.
- The portable ZIP's `setup-openfoam14.ps1` now installs the `gmsh` folder and `of14-cfmesh-test.ps1`, as the GUI installer already did. Before, a ZIP install had no Gmsh: `of14-shell.ps1` found nothing to put on PATH, `of14-env.ps1` reported `gmsh` as absent, and Stokes' Gmsh mesher could not run.

# v14.0.0-win.5 — Graph partitioners and cfMesh

- Ship the Scotch and METIS partitioners for `decomposePar`, and PT-Scotch and Zoltan for parallel redistribution and load balancing under Microsoft MPI. Their license texts are packaged under `runtime-licenses`.
- `build-thirdparty-partitioners.sh` also cross-builds PT-Scotch and Zoltan against MS-MPI, and `build-partitioners.sh` builds their adapters into `lib/msmpi`.
- Load any optional partitioner library on demand on Windows, where an unreferenced DLL is never loaded. Previously only `metis` and `scotch` decomposers and the `scotch` distributor were found.
- Link the PT-Scotch and Zoltan adapters against their dependencies on Windows, without Linux's `-lrt`.
- The import check resolves DLLs in the launcher's `PATH` order for each MPI backend, so a real partitioner in `lib/msmpi` may shadow the stub in `lib/dummy`.
- Ship cfMesh (`cartesianMesh`, `tetMesh`, `pMesh`, `cartesian2DMesh`, `generateBoundaryLayers`, `improveMeshQuality` and its surface utilities), built from the cfMesh-OpenFOAM13 fork with `patches/cfmesh` for OpenFOAM 14 and MinGW, plus `libgomp-1.dll` for its OpenMP threads.
- Add `of14-cfmesh-test.ps1` and the `cfMeshBox` example, and extend `test-windows-partitioners.ps1` to PT-Scotch and Zoltan.

# v14.0.0-win.4 — Runtime registration and clean rebuild

- Restore 91 source files that differ from another file only in case. A commit made from a Windows checkout had overwritten them with the other casing's content, which broke the library build. The tree now rebuilds cleanly from the repository.
- Build the stack-trace helper as a static library so a clean build no longer fails before `libOpenFOAM.dll` exists.
- Build the remaining libraries with upstream `src/Allwmake`, run twice so libraries that upstream orders before their dependencies still link on Windows. `build-all.sh` now fails if any library the packages need is missing.
- Add the cross-built zlib headers to the MinGW compile flags.
- Ship libraries the previous hand-written build list missed: forces, rigid-body and six-DoF motion, propeller disk, solid particles, specie transfer, and the solver and utility function objects.
- Skip the legacy `liblagrangianFunctionObjects` on Windows, where its name clashes with `libLagrangianFunctionObjects`.
- Build the applications from `build-all.sh` with upstream `applications/Allwmake`. This adds the legacy solvers, including `icoFoam`, which the bundled smoke test runs but earlier packages did not contain.
- Correct Windows runtime registration for recovered solver modules, coupled temperature and film patches, and wall-function fields in mesh utilities.
- Correct the condenser tutorial's multiphase model library name.
- Normalize Windows executable paths and `mapFields` source paths, and encode reserved characters in function-object output directory names.
- Add build and validation helpers for recovered utilities and optional METIS and Scotch partitioners. Third-party dependencies and their redistribution terms require separate review.

# v14.0.0-win.3 — Native application engine support

- Added surfaceFeatures, foamPostProcess, foamToVTK and the VTK export library.
- Added an explicit JSON environment/tool handshake for native Windows hosts.
- Added a synthetic runtime workflow test and the modern cavity tutorial.
- Documented application attachment, MPI invocation and Windows host requirements.

# v14.0.0-win.2 — MPI update

- Added optional Microsoft MPI for local parallel meshing and solving.
- Added decomposePar, reconstructPar, and redistributePar.
- Added a missing-runtime prompt and serial fallback.
- Validated cavity solving and snappyHexMesh on two and four processes.

# FoamWin changelog

## v14.0.0-win.1 — 2026-10-20

**FoamWin 14 for Windows — Initial Release**

Native 64-bit Windows serial build of Foundation OpenFOAM 14 using MinGW-w64 and
the blueCFD-derived Windows compatibility layer.

### Included

- Guided installer and portable ZIP.
- Native PowerShell launcher and Desktop/Start Menu shortcuts.
- Required compiler/runtime and stack-trace DLLs with license notices.
- A cavity example and a smoke-test script.
- Fixes for Windows DLL filename collisions, constructor initialization order,
  installation paths with spaces, shell startup, and installer registration.

### Validation

All 85 executable startup checks passed. Mesh validation and legacy icoFoam and
modern foamRun cavity simulations completed on Windows. The installed package and
actual Desktop shortcut were tested. The updated installer also passed an approved
installation test, including shortcut working directory and uninstaller registration.

### Limitations

Serial only, double precision, 32-bit labels. ParaView is installed separately.
Runtime code compilation requires additional compiler setup. A full clean rebuild
and exhaustive validation of every physical model were not performed.

### Release assets

- `OF14-win-setup.exe`
- `OF14-win.zip`
