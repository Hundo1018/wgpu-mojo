#!/usr/bin/env bash
# setup-native.sh — install the pinned wgpu-native library into a development checkout
#
# Run once after cloning: `pixi run setup-native`. Users of the package do not
# need it, because wgpu-native is a declared dependency of wgpu-mojo.
#
# Requires: curl, unzip.
# Installs to: $CONDA_PREFIX/lib/  (where the wgpu loader searches first).

set -euo pipefail

WGPU_TAG="v29.0.1.1"

# ---------------------------------------------------------------------------
# ABI pin consistency guard
# ---------------------------------------------------------------------------
# WGPU_TAG above decides which prebuilt .so a user downloads. The same ABI
# version is pinned in the repo too, and the two MUST agree:
#
#   ffi/wgpu-native-meta/wgpu-native-git-tag   canonical record of the pinned ABI
#   wgpu/_backend/wgpu_native/loader.mojo      _WGPU_NATIVE_VERSION
#
# Drift here fails silently rather than loudly: wgpu-native renumbered the
# entire 0x0003xxxx SType enum in the v29.0.0.0 -> v29.0.1.1 *patch* release,
# so a .so whose tag disagrees with our hardcoded SType constants still loads
# and still runs -- it just misreads every extras chain. Catch that before the
# download instead of debugging corrupted descriptors afterwards.
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
    REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

    META_TAG_FILE="${REPO_ROOT}/ffi/wgpu-native-meta/wgpu-native-git-tag"
    if [[ -f "${META_TAG_FILE}" ]]; then
        META_TAG="$(tr -d '[:space:]' < "${META_TAG_FILE}")"
        if [[ "${META_TAG}" != "${WGPU_TAG}" ]]; then
            echo "Error: wgpu-native ABI pin mismatch." >&2
            echo "  scripts/setup-native.sh WGPU_TAG         = ${WGPU_TAG}" >&2
            echo "  ffi/wgpu-native-meta/wgpu-native-git-tag = ${META_TAG}" >&2
            echo "Bumping the ABI means updating both, plus the SType and" >&2
            echo "feature constants in wgpu/_backend/wgpu_native/native_ext.mojo." >&2
            exit 1
        fi
    fi

    LOADER_FILE="${REPO_ROOT}/wgpu/_backend/wgpu_native/loader.mojo"
    if [[ -f "${LOADER_FILE}" ]]; then
        LOADER_TAG="$(sed -n 's/^comptime _WGPU_NATIVE_VERSION = "\(.*\)"/\1/p' "${LOADER_FILE}")"
        if [[ -n "${LOADER_TAG}" && "${LOADER_TAG}" != "${WGPU_TAG}" ]]; then
            echo "Error: wgpu-native ABI pin mismatch." >&2
            echo "  scripts/setup-native.sh WGPU_TAG      = ${WGPU_TAG}" >&2
            echo "  loader.mojo _WGPU_NATIVE_VERSION      = ${LOADER_TAG}" >&2
            exit 1
        fi
    fi
fi

# ---------------------------------------------------------------------------
# Platform detection
# ---------------------------------------------------------------------------
OS=$(uname -s)
ARCH=$(uname -m)

case "${OS}-${ARCH}" in
    Linux-x86_64)
        WGPU_ASSET="wgpu-linux-x86_64-release.zip"
        LIB_EXT="so"
        LIB_PREFIX="lib"
        ;;
    Darwin-arm64)
        WGPU_ASSET="wgpu-macos-aarch64-release.zip"
        LIB_EXT="dylib"
        LIB_PREFIX="lib"
        ;;
    Darwin-x86_64)
        WGPU_ASSET="wgpu-macos-x86_64-release.zip"
        LIB_EXT="dylib"
        LIB_PREFIX="lib"
        ;;
    *)
        echo "Unsupported platform: ${OS}-${ARCH}" >&2
        exit 1
        ;;
esac

WGPU_LIB="${LIB_PREFIX}wgpu_native.${LIB_EXT}"

# ---------------------------------------------------------------------------
# Resolve install prefix
# ---------------------------------------------------------------------------
if [[ -z "${CONDA_PREFIX:-}" ]]; then
    echo "Error: CONDA_PREFIX is not set. Activate your pixi/conda environment first:" >&2
    echo "  pixi shell   (from your project directory)" >&2
    exit 1
fi
# A set CONDA_PREFIX is not the same thing as the *right* CONDA_PREFIX. Running
# this script without activating the project environment first (plain
# `bash setup-native.sh` instead of `pixi run bash setup-native.sh`) leaves
# CONDA_PREFIX pointing at whatever base conda/micromamba env the shell was
# born with, and the library silently lands there instead of in the project --
# where nothing looks for it, and where it outlives the project that made it.
# The failure surfaces much later as "Failed to load libwgpu_native.so",
# listing a $CONDA_PREFIX that is not the one the program actually runs under.
#
# Only decidable when the current directory owns a pixi environment; the
# documented `curl ... | bash` flow and plain-conda users have no .pixi to
# compare against, so they fall through untouched.
if [[ -d "${PWD}/.pixi/envs" && "${WGPU_ALLOW_FOREIGN_PREFIX:-0}" != "1" ]]; then
    if [[ "${CONDA_PREFIX}" != "${PWD}/.pixi/envs/"* ]]; then
        echo "Error: CONDA_PREFIX points outside this project's pixi environment." >&2
        echo "  CONDA_PREFIX = ${CONDA_PREFIX}" >&2
        echo "  expected     = ${PWD}/.pixi/envs/<env>" >&2
        echo "" >&2
        echo "Installing there would put wgpu-native in an environment your" >&2
        echo "project never loads. Activate the project environment first:" >&2
        echo "  pixi run setup-native" >&2
        echo "" >&2
        echo "Set WGPU_ALLOW_FOREIGN_PREFIX=1 if the target really is intended." >&2
        exit 1
    fi
fi

INSTALL_DIR="${CONDA_PREFIX}/lib"
mkdir -p "${INSTALL_DIR}"

echo "==> Installing wgpu-native ${WGPU_TAG}"
echo "    Target: ${INSTALL_DIR}"

# ---------------------------------------------------------------------------
# Download wgpu-native
# ---------------------------------------------------------------------------
TMP=$(mktemp -d)
trap 'rm -rf "${TMP}"' EXIT

# wgpu-native is a declared run-dependency of the wgpu-mojo package, so in a
# conda environment it is normally already installed -- and overwriting a
# conda-managed file with a hand-downloaded one is how an environment starts
# lying about its own contents. Download only when it is genuinely absent.
# Set WGPU_FORCE_DOWNLOAD=1 to override.
if [[ -f "${INSTALL_DIR}/${WGPU_LIB}" && "${WGPU_FORCE_DOWNLOAD:-0}" != "1" ]]; then
    echo "--> ${WGPU_LIB} already present in ${INSTALL_DIR} — keeping it"
    echo "    (set WGPU_FORCE_DOWNLOAD=1 to replace it with ${WGPU_TAG})"
else
    echo "--> Downloading ${WGPU_ASSET} ..."
    curl -fsSL --retry 3 \
        "https://github.com/gfx-rs/wgpu-native/releases/download/${WGPU_TAG}/${WGPU_ASSET}" \
        -o "${TMP}/wgpu.zip"

    unzip -q "${TMP}/wgpu.zip" -d "${TMP}/wgpu"

    cp "${TMP}/wgpu/lib/${WGPU_LIB}" "${INSTALL_DIR}/"
    echo "    Installed ${WGPU_LIB}"
fi

# ---------------------------------------------------------------------------
# Verify
# ---------------------------------------------------------------------------
echo ""
echo "==> Installed files:"
ls -lh "${INSTALL_DIR}/${WGPU_LIB}"

echo ""
cat <<'EOF'
==> Done. Test with (mojo has no -c flag, so use a file):

cat > wgpu_check.mojo <<'MOJO'
from wgpu import Instance


def main() raises:
    _ = Instance()
    print("wgpu OK")
MOJO
mojo run wgpu_check.mojo
EOF
