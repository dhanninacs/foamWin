#!/usr/bin/env bash
# Cross-build gpuSimpleFoam, the segregated SIMPLE solver whose whole outer
# iteration runs on one NVIDIA GPU, into the MinGW OpenFOAM tree, after
# build-coupled.sh's GPU (AmgX) build. GPUSIMPLE_SOURCE is a clone of
# https://github.com/dhanninacs/gpuSimpleFoam holding the commit below. It
# installs
#   FOAM_APPBIN/amgx/gpuSimpleFoam.exe   the OpenFOAM front end (MinGW)
#   FOAM_APPBIN/amgx/gpuSimple.dll       its CUDA part (nvcc + MSVC, from
#                                        scripts/build-gpusimple.ps1 at the same
#                                        commit, GPUSIMPLE_WINDOWS_BUILD)
#   FOAM_APPBIN/amgx/libgpuAMGSolvers.dll  solver gpuAMG for any solver, when
#                                        the commit has src/gpuAMGSolvers
# beside amgxsh.dll and MSVC's C++ runtime, which build-coupled.sh installs.
# The front end calls gpuSimple.dll through its plain C API only, so MinGW
# links the MSVC import library, as it does for AmgX. The CUDA runtime is
# linked statically into gpuSimple.dll; cuBLAS, cuSPARSE and cuSOLVER (for
# AmgX) come from the user's CUDA 12 install, as for the coupled GPU build.
# It does not download anything.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
SOURCE=${OF14_SOURCE:-$REPO/OpenFOAM-14}
JOBS=${FOAM_BUILD_JOBS:-2}
GPUSIMPLE_COMMIT=371bde6197fef448352344cdc4f68288e4f31c41
: "${GPUSIMPLE_SOURCE:?Set GPUSIMPLE_SOURCE to a gpuSimpleFoam clone}"
: "${GPUSIMPLE_BUILD_ROOT:?Set GPUSIMPLE_BUILD_ROOT to a new directory}"
: "${GPUSIMPLE_WINDOWS_BUILD:?Set GPUSIMPLE_WINDOWS_BUILD to the build folder of scripts/build-gpusimple.ps1}"
for f in gpuSimple.dll gpuSimple.lib; do
    test -f "$GPUSIMPLE_WINDOWS_BUILD/$f" || { echo "Missing $GPUSIMPLE_WINDOWS_BUILD/$f" >&2; exit 1; }
done
if [ -e "$GPUSIMPLE_BUILD_ROOT" ]; then
    echo "Build directory already exists: $GPUSIMPLE_BUILD_ROOT" >&2
    exit 1
fi
git -C "$GPUSIMPLE_SOURCE" cat-file -e "$GPUSIMPLE_COMMIT^{commit}"
git clone -q --no-checkout "$GPUSIMPLE_SOURCE" "$GPUSIMPLE_BUILD_ROOT"
git -C "$GPUSIMPLE_BUILD_ROOT" checkout -q "$GPUSIMPLE_COMMIT"
# The DLL must come from the same source: its gpuSimple.h is the API the front end is built against.
cmp -s "$GPUSIMPLE_WINDOWS_BUILD/gpuSimple.h" "$GPUSIMPLE_BUILD_ROOT/src/gpuSimpleFoam/gpuSimple.h" \
    || { echo "GPUSIMPLE_WINDOWS_BUILD was not built from $GPUSIMPLE_COMMIT (gpuSimple.h differs)" >&2; exit 1; }
cmp -s "$GPUSIMPLE_WINDOWS_BUILD/gpuSimple.cu" "$GPUSIMPLE_BUILD_ROOT/src/gpuSimpleFoam/gpuSimple.cu" \
    || { echo "GPUSIMPLE_WINDOWS_BUILD was not built from $GPUSIMPLE_COMMIT (gpuSimple.cu differs)" >&2; exit 1; }
mkdir -p "$GPUSIMPLE_BUILD_ROOT/lib"
cp "$GPUSIMPLE_WINDOWS_BUILD/gpuSimple.lib" "$GPUSIMPLE_BUILD_ROOT/lib/"

cd "$SOURCE"
set +u
source etc/pre-bashrc-mingw_w64.sh
set -u
test -f "$FOAM_APPBIN/amgx/amgxsh.dll" \
    || { echo "bin/amgx/amgxsh.dll is missing: run build-coupled.sh with AMGX_WINDOWS_BUILD first" >&2; exit 1; }
# The front end reads the atmospheric-boundary-layer properties through
# OpenFOAM's atmosphericBoundaryLayer class (libatmosphericModels), which the
# base cross-build may not have built because no earlier solver needed it.
test -f "$FOAM_LIBBIN/libatmosphericModels.dll" \
    || ( cd "$SOURCE/src/atmosphericModels" && wmake -j"$JOBS" libso )
(
    export FOAM_USER_APPBIN=$FOAM_APPBIN/amgx
    export GS_LIBDIR="$GPUSIMPLE_BUILD_ROOT/lib" GS_RPATH=
    cd "$GPUSIMPLE_BUILD_ROOT/src/gpuSimpleFoam" && wmake -j"$JOBS"
)
test -f "$FOAM_APPBIN/amgx/gpuSimpleFoam.exe"
cp "$GPUSIMPLE_WINDOWS_BUILD/gpuSimple.dll" "$FOAM_APPBIN/amgx/"
# solver gpuAMG for any solver's symmetric equations (libs ("libgpuAMGSolvers.so");
# p { solver gpuAMG; }), from gpuSimpleFoam commits that have it, installed
# beside gpuSimple.dll in bin/amgx as libamgxSolvers.dll is.
if [ -d "$GPUSIMPLE_BUILD_ROOT/src/gpuAMGSolvers" ]; then
    (
        export FOAM_USER_LIBBIN=$FOAM_APPBIN/amgx
        export GS_LIBDIR="$GPUSIMPLE_BUILD_ROOT/lib" GS_RPATH=
        cd "$GPUSIMPLE_BUILD_ROOT/src/gpuAMGSolvers" && wmake -j"$JOBS" libso
    )
    x86_64-w64-mingw32-objdump -p "$FOAM_APPBIN/amgx/libgpuAMGSolvers.dll" | grep 'DLL Name: gpuSimple.dll' > /dev/null
    echo "Built $FOAM_APPBIN/amgx/libgpuAMGSolvers.dll"
fi
# Not `grep -q`: it stops reading early, and under pipefail objdump's broken pipe fails the check.
x86_64-w64-mingw32-objdump -p "$FOAM_APPBIN/amgx/gpuSimpleFoam.exe" | grep 'DLL Name: gpuSimple.dll' > /dev/null
echo "Built $FOAM_APPBIN/amgx/gpuSimpleFoam.exe (gpuSimpleFoam $GPUSIMPLE_COMMIT)"
