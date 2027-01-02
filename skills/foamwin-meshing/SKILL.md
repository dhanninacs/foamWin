---
name: foamwin-meshing
description: Mesh a CAD or STL part on Windows with FoamWin's meshers and steer the mesh from what the tools say - cleaning a dirty surface, cartesianMesh / tetMesh / pMesh with a meshDict, a surface mesh first and then the volume (stokesmesh fill with tetrahedra, polyhedra or cubes), boundary layers with an exact first height, the fast mesh check, reading what is wrong and where, repairing one place, and changing a finished mesh. Use whenever a task mentions stokesmesh, StokesMesh, cfMesh, meshDict, cartesianMesh, tetMesh, pMesh, boundary layers, y+, mesh quality, skewness, non-orthogonality, checkMesh failing, a leaky STL, or making a mesh finer, coarser or better.
---

# Meshing on FoamWin

Everything is files and arguments; nothing asks a question. Load the shell first (`. .\of14-shell.ps1 -Quiet`, see the
`foamwin-cpu-solvers` skill), then work in the case folder. Lengths are in the units of the STL, which should be metres.

**Do not guess an option.** The tool lists its own, with what each takes and what more or less of it does:

```powershell
stokesmesh commands                  # every command
stokesmesh commands fill             # one command with its options
stokesmesh commands --json           # the same for a program
```

## The loop

1. **Look at the surface.** `stokesmesh surface-check part.stl` says whether it is closed. `stokesmesh surface-details
   part.stl` lists open holes, loose pieces, short edges, knife edges, cracks, thin walls and narrow gaps, each with its
   size and place.
2. **Clean it by size**, if it needs it:

   | Trouble | Command |
   | --- | --- |
   | Cracks, unmatched seams, small holes, specks | `surface-clean a.stl -o b.stl --merge 1e-5 --holes 0.002 --pieces 0.005` |
   | Tiny steps, edges and slivers of the CAD | `surface-pinch a.stl -o b.stl --size 0.0005` |
   | Overlapping or badly leaking parts | `surface-wrap a.stl -o b.stl --size 0.001 --gap 0.003 --inside x,y,z` |

   Keep `--holes` below the width of the inlets. Wrapping shaves the surface by a fraction of `--size`; cleaning does not.
3. **Mesh it**, in one of the two ways below.
4. **Ask what is wrong.** `stokesmesh advise . --json`: `sound` says whether `checkMesh` would pass; each problem has its
   count, worst value, limit, place (`at`), the wall it is `near` and what to `try`, the most likely first. `walls` has
   the layers as they really are: how many, how high the `first` is, on what share of the wall.
5. **Change one thing** and go back to 3, or mend the one place. Stop when it is `sound` and what is left does not matter
   for the question asked. Keep the numbers of each round: the way back is often the best way on.

A mesh that passes is not a mesh that is fine enough. Make a second one with 0.7 of the size and see whether the answer
moves.

## Way A: a surface mesh first, then the volume

Follows small faces and curves closely, and the surface can be looked at before anything is filled. Uses all cores.

```powershell
stokesmesh surface-remesh part.stl -o surface.stl --length 0.002 --on blade 0.0005
stokesmesh fill . --surface surface.stl --with polyhedra --walls wall,blade --layers 8 --first 2e-5 --ratio 1.2
checkMesh
```

`--with`: `polyhedra` (the best answers for the cells), `poly-hexcore` (cubes inside, fewer cells in open spaces),
`hexcore`, `tetrahedra` (fast to make, but wall friction reads several per cent high), `hexahedra` (needs `--quads` in the
step before). Name every wall that is to have layers in `--walls`, or from win.30 the solids that are not walls in
`--walls-except inlet,outlet`: a wall that is forgotten gets no layers, and those beside it run out. Add `--strict` when
nobody reads the output: it stops where that would happen. Several bodies that share walls: `fill-bodies`.

From win.30 the tetrahedra come from Gmsh, or from StokesMesh itself where Gmsh fails; the log says which. Try the other
one with `--filler own` or `--filler gmsh` when a fill stops or its cells are poor.

**A large box of air or water** whose sides are square to the axes: name them in `--square inlet,outlet,sides` (from win.24)
with `hexcore` or `poly-hexcore`. The cubes then go right up to the sides, which gives fewer and squarer cells. From
win.26 a body may stand on one of those sides, such as a building on the ground.

**Smaller cells in one place, other layers on one wall** (from win.26), each as often as needed:

```powershell
stokesmesh fill . --surface surface.stl --with poly-hexcore --walls wing,ground --layers 12 --first 1e-5 `
  --layers-on ground 4 2e-3 1.2 --finer cone:0.6,0,0,4.4,0,0,0.5,0.9 0.16
```

## Way B: a meshDict

`cartesianMesh` (mostly hexahedra), `tetMesh` or `pMesh` (polyhedra), driven by `system/meshDict`. They cope better with
rough CAD. Start from `examples/cfMeshBox` in the installation. The surface is an STL with one solid a boundary, or an
`.fms` made with `surfaceFeatureEdges part.stl part.fms -angle 30`, which keeps the sharp edges inside one wall.

```c++
surfaceFile "part.fms";
maxCellSize 0.002;
boundaryLayers
{
    patchBoundaryLayers
    {
        wall { nLayers 6; thicknessRatio 1.2; firstLayerThickness 2e-5; exactFirstLayerThickness yes; }
    }
}
automaticSizing { minCellSize 0.0003; curvatureAngle 15; cellsAcrossGaps 4; }
```

Without `exactFirstLayerThickness yes;` the first height is squeezed where the layers do not fit: 0.05 mm where 0.1 was
asked, on one pipe. Every other addition is in StokesMesh's
[SETTINGS.md](https://github.com/dhanninacs/StokesMesh/blob/main/docs/SETTINGS.md). Give patches a type with
`renameBoundary`; without one they are read as `empty`.

## What to change for what

| You see | Change |
| --- | --- |
| Too many cells | a longer `--length` or `maxCellSize`; `--with poly-hexcore`; a larger `--growth` |
| One cell across a narrow place | `--on` with a third of its width on the walls there; `cellsAcrossGaps 4` |
| One triangle across the edge of a thin part | `--across 3` for `surface-remesh` or `fill-bodies` (from win.30) |
| Corners on a curve | `--bend 15 --shortest l/5`; `curvatureAngle 15` |
| Slanted faces in corners | fewer layers, or a smaller total height |
| Wrong y+ after a run | the first height in proportion: half the height, half the y+ |
| A few bad faces all over | `stokesmesh improve .` |
| Sound, but the solver is slow to settle | `stokesmesh improve . --whole --small 0.2` (from win.26) |
| Cells ignore a weld or trip wire on a smooth wall | `surfaceFeatureEdges part.stl part.fms -angle 30 -lines weld.txt` (from win.26) |
| Bad cells at one place | `stokesmesh refill . --around x,y,z --radius r` with about four cells |
| One bad cell, one short edge | `merge-cells . --near x,y,z`; `merge-points . --near x,y,z` |

## One passage of a rotor, or any part that repeats

From win.26. Mesh one passage and make its two sides a periodic pair. The same `--same-sides` goes to both steps:

```powershell
stokesmesh surface-remesh passage.stl -o surface.stl --length 0.003 --on blade 0.001 --same-sides side_a,side_b
stokesmesh fill . --surface surface.stl --with hexcore --walls hub,shroud,blade --layers 5 --first 3e-5 --same-sides side_a,side_b
stokesmesh pair-sides . --patches side_a,side_b
```

The sides may be curved, but their outlines must agree and they must not touch. Make the triangles on a blade smaller than it
is thick at its edges.

## Pipes, films and other simple shapes

`stokesmesh blocks . --surface part.stl --size 0.002` makes hexahedra in boxes, rings, stepped shafts and, from win.26, pipes
that meet (tees, laterals, crosses, headers). It says so when a shape is not one of these. Use it for a thin film between a
shaft and its bearing: `fill` leaves one flat cell across.

## The same body in several places

From win.24. Mesh the body once in a small box of its own, whose outside is one patch, and the flow once without the body:

```powershell
stokesmesh insert tunnel --mesh wing --outer outside --turn 0,0,1 -5 --about 0.04,0,0 -o tunnel_5deg
```

The tunnel's cells there are taken out and the gap is filled. Both meshes should be about equally fine where they meet, and
the box needs a cell or two of the tunnel's between it and every wall. The result is one ordinary mesh: copy `system` and `0`
beside it. Use it for angles of attack and positions; nothing moves while a solver runs.

## A finer mesh, or a very large one

From win.25. Every cell split into eight, layers too; `--levels 2` does it twice. Use it for a second mesh to compare with:

```powershell
stokesmesh multiply case --levels 1 --check -o finer
```

For a mesh too large for the memory, run `decomposePar` first: `multiply` then does one piece after the other in place, and
the pieces still fit. Start with fields that are the same everywhere; `reconstructPar` no longer works on it. Curved walls keep
the facets they had, the first layer is half as high after each split, and polyhedra in tight places can leave a few bad
faces, which `--check` reports.

## Changing a finished mesh

`morph` moves, turns or scales a boundary and the cells follow, so a slightly different part needs no new mesh.
`extrude` lengthens an inlet or outlet, `repeat` and `reflect` copy, `split-patch`, `merge-patches` and `rename-patch`
change boundaries, `pair-sides` makes two periodic, `export` writes Fluent, CGNS and SU2 files. A repair that would turn a
face the wrong way is refused and nothing is written.

## Rules

- **`checkMesh`** typed in the FoamWin shell is the fast one, on all cores. After OpenFOAM's checks it makes those of a flow
  solver, so it can fail a mesh that `checkMesh.exe` passes; repair with `stokesmesh improve .`. `checkMesh.exe`, or any option but `-case`,
  is OpenFOAM's.
- **Threads, not MPI**, for these meshers on one computer. `cartesianMesh -parallel` works from win.26; before that it can hang
  on five processes or more. `OMP_NUM_THREADS` sets the threads; more than eight gain little for `cartesianMesh` and `tetMesh`.
- **At a terminal the meshers ask whether to keep the mesh** (from win.27) when it misses a target. In scripts set
  `STOKESMESH_ASK=no` or pass `--yes`. `fill --tries 3` and `improve --tries 3` go on improving without asking.
- Blade passages can keep a few bad faces. Run `stokesmesh improve .` after them, then `checkMesh`.
- Write into a new folder with `-o` to keep the mesh from before.
