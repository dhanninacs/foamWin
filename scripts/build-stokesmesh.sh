#!/usr/bin/env bash
# Cross-build StokesMesh into the MinGW OpenFOAM tree, after build-all.sh.
# STOKESMESH_SOURCE is a clone of https://github.com/dhanninacs/StokesMesh with
# the commit below; this script copies it to STOKESMESH_BUILD_ROOT and installs
# the library and the meshers into FOAM_LIBBIN and FOAM_APPBIN.
# The stokesmesh tool is written in Rust. Either have cargo with the target
# x86_64-pc-windows-gnu here, or build it on Windows (cargo build --release in
# rust/, at the same commit) and set STOKESMESH_EXE to it.
# STOKESMESH_LIBBIN and STOKESMESH_APPBIN install somewhere else, for a trial.
# It does not download anything.
set -euo pipefail
REPO=$(cd "$(dirname "$0")/.." && pwd)
SOURCE=${OF14_SOURCE:-$REPO/OpenFOAM-14}
JOBS=${FOAM_BUILD_JOBS:-2}
STOKESMESH_COMMIT=cdb3048214d7ed410036a336ac505b912c35be18
TARGET=x86_64-pc-windows-gnu
: "${STOKESMESH_SOURCE:?Set STOKESMESH_SOURCE to a StokesMesh clone}"
: "${STOKESMESH_BUILD_ROOT:?Set STOKESMESH_BUILD_ROOT to a new directory}"
if [ -e "$STOKESMESH_BUILD_ROOT" ]; then
    echo "Build directory already exists: $STOKESMESH_BUILD_ROOT" >&2
    exit 1
fi
if [ -n "${STOKESMESH_EXE:-}" ]; then
    test -f "$STOKESMESH_EXE" || { echo "No such file: $STOKESMESH_EXE" >&2; exit 1; }
elif ! rustc --print sysroot >/dev/null 2>&1 || [ ! -d "$(rustc --print sysroot)/lib/rustlib/$TARGET" ]; then
    echo "The stokesmesh tool needs cargo with the target $TARGET, or STOKESMESH_EXE" >&2
    exit 1
fi
git -C "$STOKESMESH_SOURCE" cat-file -e "$STOKESMESH_COMMIT^{commit}"
git clone -q --no-checkout "$STOKESMESH_SOURCE" "$STOKESMESH_BUILD_ROOT"
git -C "$STOKESMESH_BUILD_ROOT" checkout -q "$STOKESMESH_COMMIT"

cd "$SOURCE"
set +u
source etc/pre-bashrc-mingw_w64.sh
set -u
export WM_THIRD_PARTY_DIR=$(cd .. && pwd)
export FOAM_EXT_LIBBIN=$WM_THIRD_PARTY_DIR/platforms/linuxmingw-w64GccDPInt32/lib
# Install beside OpenFOAM's own libraries and tools so the packages ship them
export FOAM_USER_LIBBIN=${STOKESMESH_LIBBIN:-$FOAM_LIBBIN} FOAM_USER_APPBIN=${STOKESMESH_APPBIN:-$FOAM_APPBIN}
mkdir -p "$FOAM_USER_LIBBIN" "$FOAM_USER_APPBIN"
cd "$STOKESMESH_BUILD_ROOT"
wmake -j "$JOBS" libso meshLibrary
wmake -all -j "$JOBS" executables
wmake -all -j "$JOBS" utilities
if [ -z "${STOKESMESH_EXE:-}" ]; then
    (cd rust && CARGO_TARGET_X86_64_PC_WINDOWS_GNU_LINKER=x86_64-w64-mingw32-gcc cargo build --release --locked --target "$TARGET")
    STOKESMESH_EXE=rust/target/$TARGET/release/stokesmesh.exe
fi
cp "$STOKESMESH_EXE" "$FOAM_USER_APPBIN/stokesmesh.exe"
for file in "$FOAM_USER_LIBBIN/libmeshLibrary.dll" "$FOAM_USER_APPBIN"/{cartesianMesh,cartesian2DMesh,tetMesh,pMesh,generateBoundaryLayers,surfaceFeatureEdges,stokesmesh}.exe; do
    test -f "$file" || { echo "Not built: $file" >&2; exit 1; }
done
