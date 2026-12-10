# FoamWin GPU benchmark

- GPU: NVIDIA RTX 4000 Ada Generation, 597.21, 20475 MiB
- CPU: 13th Gen Intel(R) Core(TM) i9-13900, 24 cores / 24 threads; CPU runs on 10 MS-MPI ranks
- CUDA runtime: CUDA 12.9 toolkit
- FoamWin: v14.0.0-win.16 release ZIP, run natively
- CPU load when the run started: 23 %
- 2026-12-11 02:25; wall seconds per step from runs of 10 and 10 + 60 steps

## cavity, seconds per step

| Cells | Solver | Ranks | Seconds | Steps | Against foamRun |
| ---: | --- | ---: | ---: | ---: | ---: |
| 32,768 | foamRun (GAMG) | 10 | 0.0064 | 600 |  |
| 32,768 | gpuSimpleFoam | 1 | 0.0023 | 600 | 2.77x |
| 262,144 | foamRun (GAMG) | 10 | 0.0735 | 60 |  |
| 262,144 | gpuSimpleFoam | 1 | 0.0188 | 60 | 3.92x |
| 1,000,000 | foamRun (GAMG) | 10 | 0.6821 | 60 |  |
| 1,000,000 | gpuSimpleFoam | 1 | 0.0340 | 60 | 20.04x |

- gpuSimpleFoam (1 rank) is faster than foamRun from 32,768 cells.

## cavity, wall seconds to residualControl 1e-5

| Cells | Solver | Ranks | Seconds | Steps | Against foamRun |
| ---: | --- | ---: | ---: | ---: | ---: |
| 32,768 | foamRun (GAMG) | 10 | 2.5 | 296 |  |
| 32,768 | gpuSimpleFoam | 1 | 1.6 | 293 | 1.55x |
| 32,768 | coupledSimpleFoamAmgX | 1 | 3.5 | 11 | 0.72x |
| 262,144 | foamRun (GAMG) | 10 | 67.0 | 926 |  |
| 262,144 | gpuSimpleFoam | 1 | 16.3 | 919 | 4.10x |
| 262,144 | coupledSimpleFoamAmgX | 1 | 66.1 | 11 | 1.01x |
| 1,000,000 | foamRun (GAMG) | 10 | 1,301.0 | 1902 |  |
| 1,000,000 | gpuSimpleFoam | 1 | 103.2 | 1888 | 12.61x |
| 1,000,000 | coupledSimpleFoamAmgX | 1 | 112.7 | 10 | 11.55x |

- gpuSimpleFoam (1 rank) is faster than foamRun from 32,768 cells.

- coupledSimpleFoamAmgX (1 rank) is faster than foamRun from 262,144 cells.

## duct, seconds per step

| Cells | Solver | Ranks | Seconds | Steps | Against foamRun |
| ---: | --- | ---: | ---: | ---: | ---: |
| 20,480 | foamRun (GAMG) | 10 | 0.0055 | 600 |  |
| 20,480 | gpuSimpleFoam | 1 | 0.0013 | 6000 | 4.09x |
| 163,840 | foamRun (GAMG) | 10 | 0.0508 | 60 |  |
| 163,840 | gpuSimpleFoam | 1 | 0.0047 | 600 | 10.72x |
| 625,000 | foamRun (GAMG) | 10 | 0.6586 | 60 |  |
| 625,000 | gpuSimpleFoam | 1 | 0.0281 | 600 | 23.42x |

- gpuSimpleFoam (1 rank) is faster than foamRun from 20,480 cells.

## transient, seconds per step

| Cells | Solver | Ranks | Seconds | Steps | Against foamRun |
| ---: | --- | ---: | ---: | ---: | ---: |
| 32,768 | foamRun (GAMG) | 10 | 0.0179 | 60 |  |
| 32,768 | foamRun, solver AmgX | 1 | 0.0682 | 60 | 0.26x |
| 32,768 | foamRun, solver AmgX | 10 | 0.0523 | 60 | 0.34x |
| 262,144 | foamRun (GAMG) | 10 | 0.2679 | 60 |  |
| 262,144 | foamRun, solver AmgX | 1 | 0.9478 | 60 | 0.28x |
| 262,144 | foamRun, solver AmgX | 10 | 0.3752 | 60 | 0.71x |
| 1,000,000 | foamRun (GAMG) | 10 | 2.4495 | 60 |  |
| 1,000,000 | foamRun, solver AmgX | 1 | 2.4505 | 60 | 1.00x |
| 1,000,000 | foamRun, solver AmgX | 10 | 1.3347 | 60 | 1.84x |

- foamRun, solver AmgX (1 rank) is not faster than foamRun at any size measured.

- foamRun, solver AmgX (10 ranks) is faster than foamRun from 1,000,000 cells.
