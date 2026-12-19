#!/usr/bin/env bash
# Cross-build gpuSimpleFoam, the segregated SIMPLE solver whose whole outer
# iteration runs on one NVIDIA GPU, into the MinGW OpenFOAM tree, after
# build-coupled.sh's GPU (AmgX) build. GPUSIMPLE_SOURCE is a clone of
# https://github.com/dhanninacs/gpuSimpleFoam holding the commit below. It
# installs
#   FOAM_APPBIN/amgx/gpuSimpleFoam.exe   the OpenFOAM front end (MinGW)
#   FOAM_APPBIN/amgx/gpuPimpleFoam.exe   the same front end for transient cases,
#                                        when the commit has src/gpuPimpleFoam
#   FOAM_APPBIN/amgx/gpuSimple.dll       its CUDA part (nvcc + MSVC, from
#                                        scripts/build-gpusimple.ps1 at the same
#                                        commit, GPUSIMPLE_WINDOWS_BUILD)
#   FOAM_APPBIN/amgx/libgpuAMGSolvers.dll  solver gpuAMG for any solver, when
#                                        the commit has src/gpuAMGSolvers
# beside amgxsh.dll and MSVC's C++ runtime, which build-coupled.sh installs.
#
# A commit that runs foamMultiRun cases (src/gpuSimpleFoam/conjugateEnergy.C)
# also links the front end to AmgX, for the temperature of every region, and
# compiles Eigen in as its CPU fallback. It then needs build-coupled.sh's
# AMGX_WINDOWS_BUILD (amgxsh.lib) and AMGX_INCLUDE (amgx_c.h), and the Eigen 3
# headers in EIGEN_INCLUDE (default /usr/include/eigen3).
# The front end calls gpuSimple.dll through its plain C API only, so MinGW
# links the MSVC import library, as it does for AmgX. The CUDA runtime is
# linked statically into gpuSimple.dll; cuBLAS, cuSPARSE and cuSOLVER (for
# AmgX) come from the user's CUDA 12 install, as for the coupled GPU build.
# It does not download anything.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
SOURCE=${OF14_SOURCE:-$REPO/OpenFOAM-14}
JOBS=${FOAM_BUILD_JOBS:-2}
GPUSIMPLE_COMMIT=a3d3906c78f70ce6d617be66f71fa0832181892e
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
# foamMultiRun support: the front end links amgxsh and includes Eigen
FRONT_END_AMGX=
if [ -f "$GPUSIMPLE_BUILD_ROOT/src/gpuSimpleFoam/conjugateEnergy.C" ]; then
    : "${AMGX_WINDOWS_BUILD:?Set AMGX_WINDOWS_BUILD to the Release folder of scripts/build-amgx.ps1 (amgxsh.lib)}"
    : "${AMGX_INCLUDE:?Set AMGX_INCLUDE to the AmgX 2.5.0 source include folder (amgx_c.h)}"
    EIGEN_INCLUDE=${EIGEN_INCLUDE:-/usr/include/eigen3}
    test -f "$EIGEN_INCLUDE/Eigen/Sparse" \
        || { echo "Eigen 3 headers not found in $EIGEN_INCLUDE (set EIGEN_INCLUDE)" >&2; exit 1; }
    FRONT_END_AMGX="$GPUSIMPLE_BUILD_ROOT/amgx-prefix"
    mkdir -p "$FRONT_END_AMGX/include" "$FRONT_END_AMGX/lib"
    cp "$AMGX_INCLUDE"/*.h "$FRONT_END_AMGX/include/"
    cp "$AMGX_WINDOWS_BUILD/amgxsh.lib" "$FRONT_END_AMGX/lib/"
fi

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
    if [ -n "$FRONT_END_AMGX" ]; then
        export AMGX_DIR="$FRONT_END_AMGX" AMGX_RPATH= EIGEN_INC="-I$EIGEN_INCLUDE"
    fi
    cd "$GPUSIMPLE_BUILD_ROOT/src/gpuSimpleFoam" && wmake -j"$JOBS"
    # gpuPimpleFoam: transient (PISO) from the same front end and gpuSimple.dll
    if [ -d "$GPUSIMPLE_BUILD_ROOT/src/gpuPimpleFoam" ]; then
        cd "$GPUSIMPLE_BUILD_ROOT/src/gpuPimpleFoam" && wmake -j"$JOBS"
    fi
)
test -f "$FOAM_APPBIN/amgx/gpuSimpleFoam.exe"
if [ -d "$GPUSIMPLE_BUILD_ROOT/src/gpuPimpleFoam" ]; then
    test -f "$FOAM_APPBIN/amgx/gpuPimpleFoam.exe"
    x86_64-w64-mingw32-objdump -p "$FOAM_APPBIN/amgx/gpuPimpleFoam.exe" | grep 'DLL Name: gpuSimple.dll' > /dev/null
    echo "Built $FOAM_APPBIN/amgx/gpuPimpleFoam.exe"
fi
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
if [ -n "$FRONT_END_AMGX" ]; then
    x86_64-w64-mingw32-objdump -p "$FOAM_APPBIN/amgx/gpuSimpleFoam.exe" | grep 'DLL Name: amgxsh.dll' > /dev/null
fi
echo "Built $FOAM_APPBIN/amgx/gpuSimpleFoam.exe (gpuSimpleFoam $GPUSIMPLE_COMMIT)"
