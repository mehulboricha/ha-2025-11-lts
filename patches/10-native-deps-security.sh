#!/bin/sh
# 10-native-deps-security.sh — Install prebuilt native security bumps if present.
# Targets: Brotli==1.2.1 (CVE-2026-111497), pillow==13.0.0 (CVE-2026-112393),
#          cryptography==46.0.7 (CVE-2026-26007).
# Built during Docker multi-stage build into /opt/ha-lts/native-wheels;
# skips cleanly (11) at runtime if prebuilt wheels are not present.
# Exit codes: 0=APPLIED, 10=ALREADY_PATCHED, 11=SKIPPED, 1=FAILED

set -u

BROTLI_VER="1.2.1"
PILLOW_VER="13.0.0"
CRYPTO_VER="46.0.7"

NATIVE_WHEEL_DIR="${HA_LTS_NATIVE_WHEEL_DIR:-/opt/ha-lts/native-wheels}"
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

if [ ! -d "${NATIVE_WHEEL_DIR}" ] || ! ls "${NATIVE_WHEEL_DIR}"/*.whl >/dev/null 2>&1; then
    log "No prebuilt native wheels in ${NATIVE_WHEEL_DIR}; skipping."
    exit 11
fi

if [ "${HA_LTS_DRY_RUN:-0}" = "1" ]; then
    log "DRY RUN: would install prebuilt native wheels from ${NATIVE_WHEEL_DIR}"
    exit 11
fi

if [ -x "${UV_BIN}" ]; then
    "${UV_BIN}" pip install --system --no-deps --no-index "${NATIVE_WHEEL_DIR}"/*.whl && {
        log "Installed Brotli=${BROTLI_VER}, pillow=${PILLOW_VER}, cryptography=${CRYPTO_VER}."
        exit 0
    }
fi

if [ -x "${PIP_BIN}" ]; then
    "${PIP_BIN}" install --no-deps --no-index --no-cache-dir "${NATIVE_WHEEL_DIR}"/*.whl && {
        log "Installed Brotli=${BROTLI_VER}, pillow=${PILLOW_VER}, cryptography=${CRYPTO_VER}."
        exit 0
    }
fi

log "ERROR: Failed to install native wheels from ${NATIVE_WHEEL_DIR}."
exit 1
