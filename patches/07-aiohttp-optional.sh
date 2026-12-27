#!/bin/sh
# 07-aiohttp-optional.sh — Opt-in aiohttp==3.13.4 security bump (HA_LTS_UPGRADE_AIOHTTP=1).
# Note: HA 2025.11.3 pins aiohttp==3.13.2 in its package metadata; upgrading causes
# `pip check` to report a metadata mismatch even though runtime dependencies are compatible.
# Exit codes: 0=APPLIED, 10=ALREADY_PATCHED, 11=SKIPPED, 12=OFFLINE_DEFERRED, 1=FAILED

set -u

TARGET_AIOHTTP_VERSION="3.13.4"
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
assert ver >= (3, 13, 4)
' >/dev/null 2>&1; then
    log "Already upgraded (aiohttp >= ${TARGET_AIOHTTP_VERSION})."
    exit 10
fi

if [ "${HA_LTS_DRY_RUN:-0}" = "1" ]; then
    log "DRY RUN: would upgrade aiohttp to ${TARGET_AIOHTTP_VERSION}"
    exit 11
fi

install_wheel() {
    whl="$1"
    if [ -x "${UV_BIN}" ]; then
        "${UV_BIN}" pip install --system --no-deps --no-index "${whl}" && return 0
    fi
    if [ -x "${PIP_BIN}" ]; then
        "${PIP_BIN}" install --no-deps --no-index --no-cache-dir "${whl}" && return 0
    fi
    return 1
}

cached_whl=$(ls "${AIOHTTP_CACHE_DIR}"/aiohttp-"${TARGET_AIOHTTP_VERSION}"*.whl 2>/dev/null | head -n 1 || true)
if [ -n "${cached_whl}" ] && [ -f "${cached_whl}" ]; then
    log "Installing aiohttp==${TARGET_AIOHTTP_VERSION} from local cache..."
    if install_wheel "${cached_whl}"; then
        log "Upgraded aiohttp to ${TARGET_AIOHTTP_VERSION} (offline cache)."
        exit 0
    fi
fi

TMP_DIR="$(mktemp -d /tmp/ha-lts-aiohttp.XXXXXX 2>/dev/null || true)"
if [ -z "${TMP_DIR}" ] || [ ! -d "${TMP_DIR}" ]; then
    log "ERROR: Unable to create temporary directory."
    exit 1
fi
trap 'rm -rf "${TMP_DIR}"' EXIT INT TERM

log "Downloading aiohttp==${TARGET_AIOHTTP_VERSION}..."
if ! "${PIP_BIN}" download --no-deps --dest "${TMP_DIR}" "aiohttp==${TARGET_AIOHTTP_VERSION}" >/dev/null 2>&1; then
    log "WARNING: Failed to download aiohttp==${TARGET_AIOHTTP_VERSION} (offline?); deferring."
    exit 12
fi

dl_whl=$(ls "${TMP_DIR}"/aiohttp-"${TARGET_AIOHTTP_VERSION}"*.whl 2>/dev/null | head -n 1 || true)
if [ -z "${dl_whl}" ] || [ ! -f "${dl_whl}" ]; then
    log "ERROR: Downloaded aiohttp wheel not found."
    exit 1
fi

if mkdir -p "${AIOHTTP_CACHE_DIR}" 2>/dev/null && [ -w "${AIOHTTP_CACHE_DIR}" ]; then
    cp "${dl_whl}" "${AIOHTTP_CACHE_DIR}/" 2>/dev/null || true
fi

if ! install_wheel "${dl_whl}"; then
    log "ERROR: Failed to install aiohttp==${TARGET_AIOHTTP_VERSION}."
    exit 1
fi

log "Upgraded aiohttp to ${TARGET_AIOHTTP_VERSION}."
exit 0
