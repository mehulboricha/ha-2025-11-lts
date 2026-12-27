#!/bin/sh
# 07-aiohttp-optional.sh — Upgrade aiohttp to 3.14.4 (+ yarl>=1.25.1), fixing 20+ PYSEC-2026-* CVEs.
# Note: HA 2025.11.3 pins aiohttp==3.13.2 and yarl==1.22.0 in its package metadata;
# runtime dependencies are compatible, though `pip check` reports those two metadata pins.
# Exit codes: 0=APPLIED, 10=ALREADY_PATCHED, 11=SKIPPED, 12=OFFLINE_DEFERRED, 1=FAILED

set -u

TARGET_AIOHTTP_VERSION="3.14.4"
CACHE_BASE="${HA_LTS_CACHE_DIR:-/config/.ha-lts-cache}"
AIOHTTP_CACHE_DIR="${CACHE_BASE}/wheels/aiohttp"

PYTHON_BIN="${PYTHON_BIN:-/usr/local/bin/python3}"
UV_BIN="/usr/local/bin/uv"
PIP_BIN="/usr/local/bin/pip"

log() {
    printf '[ha-lts:07-aiohttp] %s\n' "$1"
}

if "${PYTHON_BIN}" -c '
import aiohttp
ver = tuple(int(x) for x in aiohttp.__version__.split(".")[:3])
assert ver >= (3, 14, 4)
' >/dev/null 2>&1; then
    log "Already upgraded (aiohttp >= ${TARGET_AIOHTTP_VERSION})."
    exit 10
fi

if [ "${HA_LTS_DRY_RUN:-0}" = "1" ]; then
    log "DRY RUN: would upgrade aiohttp to ${TARGET_AIOHTTP_VERSION}"
    exit 11
fi

install_from_dir() {
    dir="$1"
    if [ -x "${UV_BIN}" ]; then
        "${UV_BIN}" pip install --system --no-index --find-links "${dir}" "aiohttp==${TARGET_AIOHTTP_VERSION}" && return 0
    fi
    if [ -x "${PIP_BIN}" ]; then
        "${PIP_BIN}" install --no-index --no-cache-dir --find-links "${dir}" "aiohttp==${TARGET_AIOHTTP_VERSION}" && return 0
    fi
    return 1
}

if [ -d "${AIOHTTP_CACHE_DIR}" ] && ls "${AIOHTTP_CACHE_DIR}"/aiohttp-"${TARGET_AIOHTTP_VERSION}"*.whl >/dev/null 2>&1; then
    log "Installing aiohttp==${TARGET_AIOHTTP_VERSION} from local cache..."
    if install_from_dir "${AIOHTTP_CACHE_DIR}"; then
        log "Upgraded aiohttp to ${TARGET_AIOHTTP_VERSION} (offline cache)."
        exit 0
    fi
    log "WARNING: Cached install failed; attempting online download."
fi

TMP_DIR="$(mktemp -d /tmp/ha-lts-aiohttp.XXXXXX 2>/dev/null || true)"
if [ -z "${TMP_DIR}" ] || [ ! -d "${TMP_DIR}" ]; then
    log "ERROR: Unable to create temporary directory."
    exit 1
fi
trap 'rm -rf "${TMP_DIR}"' EXIT INT TERM

log "Downloading aiohttp==${TARGET_AIOHTTP_VERSION}..."
if ! "${PIP_BIN}" download --dest "${TMP_DIR}" "aiohttp==${TARGET_AIOHTTP_VERSION}" >/dev/null 2>&1; then
    log "WARNING: Failed to download aiohttp==${TARGET_AIOHTTP_VERSION} (offline?); deferring."
    exit 12
fi

if mkdir -p "${AIOHTTP_CACHE_DIR}" 2>/dev/null && [ -w "${AIOHTTP_CACHE_DIR}" ]; then
    cp "${TMP_DIR}"/*.whl "${AIOHTTP_CACHE_DIR}/" 2>/dev/null || true
fi

if ! install_from_dir "${TMP_DIR}"; then
    log "ERROR: Failed to install aiohttp==${TARGET_AIOHTTP_VERSION}."
    exit 1
fi

log "Upgraded aiohttp to ${TARGET_AIOHTTP_VERSION}."
exit 0
