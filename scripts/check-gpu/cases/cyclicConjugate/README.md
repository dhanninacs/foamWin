# cyclicConjugate — cyclic conjugate heat transfer

A small conjugate case that exercises the **cyclic** branch of the combined
fluid/solid temperature system. It is the regression test for the bug where
`conjugateEnergy::assemble` skipped every coupled patch, leaving the cyclic
sides adiabatic in `T` while the p-U system kept them periodic.

## Setup

A 1 × 1 m, one-cell-thick channel (1 600 cells), periodic in `y` with
`cyclic_lo` <-> `cyclic_hi`. A hot solid block (160 cells) sits inside the
fluid, attached to the inlet wall at `x = 0` (350 K); the fluid enters at
300 K with `U = (1, 0, 0)`. The block is asymmetric in `y`, so the fluid
temperature at the two cyclic sides differs unless the periodic coupling
is actually in the temperature system.

- `COUPLED`: `solveEnergy yes`, `Pr 0.7`, `rhoCp 1`, `solidRegions (solid)`,
  `conjugateSolver Eigen`, `linearSolver SparseLU`.
- Run with `coupledSimpleFoam -region fluid`.

## What `Allrun` checks

- The coupled solve converges.
- `conjugate cyclic check: fluid cyclic_lo <-> cyclic_hi: max |T - T_nbr|`
  is below `1e-8` K. An adiabatic cyclic leaves this at the O(10) K level.
- A `cyclic flux check` line is present.

The case runs in a few seconds, serially, and needs only the Eigen backend.
