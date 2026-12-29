#!/bin/sh
# 10-native-deps-security.sh — Install prebuilt native security bumps.
# Targets: Brotli==1.2.1 (CVE-2026-111497), pillow==13.0.0 (CVE-2026-112393),
#          cryptography==46.0.7 (CVE-2026-26007).
# Checks local /opt/ha-lts/native-wheels, then ${HA_LTS_CACHE_DIR}/wheels/native/<arch>,
# then downloads native-wheels-<arch>.tar.gz from GitHub Releases (`native-wheels`).
# Exit codes: 0=APPLIED, 10=ALREADY_PATCHED, 11=SKIPPED, 12=OFFLINE_DEFERRED, 1=FAILED

set -u

BROTLI_VER="1.2.1"
PILLOW_VER="13.0.0"
CRYPTO_VER="46.0.7"

NATIVE_WHEELS_BASE_URL="${HA_LTS_NATIVE_WHEELS_URL:-https://github.com/mehulboricha/ha-2025-11-lts/releases/download/native-wheels}"
CACHE_BASE="${HA_LTS_CACHE_DIR:-/config/.ha-lts-cache}"
ARCH="$(uname -m 2>/dev/null || echo unknown)"
CACHE_ARCH_DIR="${CACHE_BASE}/wheels/native/${ARCH}"
LOCAL_WHEEL_DIR="${HA_LTS_NATIVE_WHEEL_DIR:-/opt/ha-lts/native-wheels}"

PYTHON_BIN="${PYTHON_BIN:-/usr/local/bin/python3}"
UV_BIN="/usr/local/bin/uv"
PIP_BIN="/usr/local/bin/pip"

log() {
    printf '[ha-lts:10-native-deps] %s\n' "$1"
}

if "${PYTHON_BIN}" -c "
import importlib.metadata as m
def v(p): return tuple(int(x) for x in m.version(p).split('.')[:3])
assert v('Brotli') >= (1, 2, 1)
assert v('pillow') >= (13, 0, 0)
assert v('cryptography') >= (46, 0, 7)
" >/dev/null 2>&1; then
    log "Already patched (Brotli, pillow, cryptography)."
    exit 10
fi

if [ "${HA_LTS_DRY_RUN:-0}" = "1" ]; then
    log "DRY RUN: would install Brotli==${BROTLI_VER}, pillow==${PILLOW_VER}, cryptography==${CRYPTO_VER} (${ARCH})"
    exit 11
fi

install_from_dir() {
    dir="$1"
    if [ -x "${UV_BIN}" ]; then
        "${UV_BIN}" pip install --system --no-deps --no-index "${dir}"/*.whl && return 0
    fi
    if [ -x "${PIP_BIN}" ]; then
        "${PIP_BIN}" install --no-deps --no-index --no-cache-dir "${dir}"/*.whl && return 0
    fi
    return 1
}

# 1. Local directory (e.g. Docker build-time mount)
if [ -d "${LOCAL_WHEEL_DIR}" ] && ls "${LOCAL_WHEEL_DIR}"/*.whl >/dev/null 2>&1; then
    log "Installing native wheels from ${LOCAL_WHEEL_DIR}..."
    install_from_dir "${LOCAL_WHEEL_DIR}" || exit 1
    log "Installed Brotli=${BROTLI_VER}, pillow=${PILLOW_VER}, cryptography=${CRYPTO_VER}."
    exit 0
fi

# 2. Persistent cache directory
if [ -d "${CACHE_ARCH_DIR}" ] && ls "${CACHE_ARCH_DIR}"/*.whl >/dev/null 2>&1; then
    log "Installing native wheels from cache (${CACHE_ARCH_DIR})..."
    if install_from_dir "${CACHE_ARCH_DIR}"; then
        log "Installed Brotli=${BROTLI_VER}, pillow=${PILLOW_VER}, cryptography=${CRYPTO_VER} (offline cache)."
        exit 0
    fi
    log "WARNING: Cached install failed; attempting online download."
fi

# 3. Download prebuilt tarball from native-wheels GitHub Release
TARBALL="native-wheels-${ARCH}.tar.gz"
DL_URL="${NATIVE_WHEELS_BASE_URL%/}/${TARBALL}"

TMP_DIR="$(mktemp -d /tmp/ha-lts-native.XXXXXX 2>/dev/null || true)"
if [ -z "${TMP_DIR}" ] || [ ! -d "${TMP_DIR}" ]; then
    log "ERROR: Unable to create temporary directory."
    exit 1
fi
trap 'rm -rf "${TMP_DIR}"' EXIT INT TERM

mkdir -p "${TMP_DIR}/wheels"
download_ok=0
if command -v curl >/dev/null 2>&1 && curl -fsSL --connect-timeout 15 --max-time 120 -o "${TMP_DIR}/${TARBALL}" "${DL_URL}"; then
    tar -xzf "${TMP_DIR}/${TARBALL}" -C "${TMP_DIR}/wheels" && download_ok=1
elif command -v wget >/dev/null 2>&1 && wget -q -T 30 -O "${TMP_DIR}/${TARBALL}" "${DL_URL}"; then
    tar -xzf "${TMP_DIR}/${TARBALL}" -C "${TMP_DIR}/wheels" && download_ok=1
fi

if [ "${download_ok}" -eq 0 ]; then
    log "Release asset ${TARBALL} unavailable; trying PyPI binary wheels (${ARCH})..."
    if "${PIP_BIN}" download --only-binary=:all: --no-deps --dest "${TMP_DIR}/wheels" \
        "Brotli==${BROTLI_VER}" "pillow==${PILLOW_VER}" "cryptography==${CRYPTO_VER}" >/dev/null 2>&1; then
        download_ok=1
    else
        log "WARNING: Failed to obtain native wheels for ${ARCH} (offline or no binary wheel); deferring."
        exit 12
    fi
fi

if mkdir -p "${CACHE_ARCH_DIR}" 2>/dev/null && [ -w "${CACHE_ARCH_DIR}" ]; then
    cp "${TMP_DIR}/wheels"/*.whl "${CACHE_ARCH_DIR}/" 2>/dev/null || true
fi

if ! install_from_dir "${TMP_DIR}/wheels"; then
    log "ERROR: Failed to install native wheels."
    exit 1
fi

log "Installed Brotli=${BROTLI_VER}, pillow=${PILLOW_VER}, cryptography=${CRYPTO_VER} (${ARCH})."
exit 0
