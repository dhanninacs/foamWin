<h1 align="center">FoamWin</h1>

<p align="center">
  <b>OpenFOAM&nbsp;14, native on Windows.</b><br>
  Ordinary <code>.exe</code> files, an installer and a PowerShell launcher. No WSL, no virtual machine, no Docker.
</p>

<p align="center">
  <a href="https://stokescfd.com/foamwin/"><b>stokescfd.com/foamwin</b></a> ·
  <a href="https://github.com/dhanninacs/foamWin/releases/latest">Download</a> ·
  <a href="docs/MANUAL.md">Manual</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="https://stokescfd.com/">Stokes GUI</a>
</p>

<p align="center">
  <a href="https://buymeacoffee.com/csdhan"><img src="https://img.shields.io/badge/Buy%20me%20a%20coffee-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=black" alt="Buy me a coffee"></a>
</p>

- **All of OpenFOAM 14.** The Foundation release, with your tutorials and dictionaries unchanged.
- **Meshing.** blockMesh, snappyHexMesh and [StokesMesh](https://github.com/dhanninacs/StokesMesh), our fork of cfMesh, with the Scotch, METIS, PT-Scotch and Zoltan partitioners.
- **Parallel.** Several cores through [Microsoft MPI](https://www.microsoft.com/en-us/download/details.aspx?id=105289), which is optional.
- **On an NVIDIA GPU.** gpuSimpleFoam, gpuPimpleFoam and a coupled solver. A 2.1M-cell heated duct took 73 s, against 1,711 s for `foamRun` on 10 cores. On small meshes the CPU is often faster ([all the numbers](https://stokescfd.com/foamwin/#numbers)).
- **Made to be driven.** [Attach your own program](docs/NATIVE-ENGINE.md), give an AI agent the [skills](skills/), or use the [Stokes](https://stokescfd.com/) window.

## Start

Run `OF14-win-setup.exe` from the [latest release](https://github.com/dhanninacs/foamWin/releases/latest), or extract
`OF14-win.zip` anywhere and open `of14-shell.bat`. Then, in the installation folder:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ./of14-smoke-test.ps1
```

It meshes and solves a small cavity and checks for `Mesh OK`. ParaView is separate.
The [manual](docs/MANUAL.md) covers parallel runs, the GPU solvers, limits and building from source.

## Licence

GPLv3: see [LICENSE](LICENSE) and [OpenFOAM's COPYING](OpenFOAM-14/COPYING), with the OpenFOAM Foundation's and
blueCFD/blueCAPE's attribution kept. Third-party DLLs keep their own licences.

<sub>An independent community port, not an official OpenFOAM distribution. OPENFOAM® is a registered trade mark of OpenCFD Limited. FoamWin is not approved or endorsed by OpenCFD Limited or the OpenFOAM Foundation.</sub>
