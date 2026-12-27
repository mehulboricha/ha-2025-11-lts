#!/bin/sh
# 08-webostv-fix.sh — Backport HA 2026.12.3 LG webOS TV integration & aiowebostv==2.0.3.
# Fixes LG webOS firmware pairing rejection (403/401, WSS port 3001 fallback).
# Exit codes: 0=APPLIED, 10=ALREADY_PATCHED, 11=SKIPPED, 12=OFFLINE_DEFERRED, 1=FAILED

set -u

TARGET_AIOWEBOSTV_VERSION="2.0.3"
SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
ASSETS_DIR="${SCRIPT_DIR}/assets/webostv"
HA_SRC_ROOT="${HA_LTS_SRC_ROOT:-/usr/src/homeassistant/homeassistant}"
TARGET_DIR="${HA_SRC_ROOT}/components/webostv"
MARKER_FILE="${TARGET_DIR}/.ha-lts-webostv-2026.12.3"

CACHE_BASE="${HA_LTS_CACHE_DIR:-/config/.ha-lts-cache}"
WEBOSTV_CACHE_DIR="${CACHE_BASE}/wheels/webostv"

PYTHON_BIN="${PYTHON_BIN:-/usr/local/bin/python3}"
UV_BIN="/usr/local/bin/uv"
PIP_BIN="/usr/local/bin/pip"

log() {
    printf '[ha-lts:08-webostv] %s\n' "$1"
}

if [ ! -d "${ASSETS_DIR}" ]; then
    log "ERROR: webostv assets directory not found: ${ASSETS_DIR}"
    exit 1
fi

# 1. Fast idempotent check
if [ -f "${MARKER_FILE}" ] && "${PYTHON_BIN}" -c '
import importlib.metadata as m
ver = tuple(int(x) for x in m.version("aiowebostv").split(".")[:3])
assert ver >= (2, 0, 3)
' >/dev/null 2>&1; then
    log "Already patched (webostv 2026.12.3 + aiowebostv >= ${TARGET_AIOWEBOSTV_VERSION})."
    exit 10
fi

if [ "${HA_LTS_DRY_RUN:-0}" = "1" ]; then
    log "DRY RUN: would upgrade aiowebostv to ${TARGET_AIOWEBOSTV_VERSION} and update ${TARGET_DIR}"
    exit 11
fi

install_from_dir() {
    dir="$1"
    if [ -x "${UV_BIN}" ]; then
        "${UV_BIN}" pip install --system --no-index --find-links "${dir}" "aiowebostv==${TARGET_AIOWEBOSTV_VERSION}" && return 0
    fi
    if [ -x "${PIP_BIN}" ]; then
        "${PIP_BIN}" install --no-index --no-cache-dir --find-links "${dir}" "aiowebostv==${TARGET_AIOWEBOSTV_VERSION}" && return 0
    fi
    return 1
}

# 2. Install aiowebostv==2.0.3 (cache-first, offline-resilient)
need_pkg=1
if "${PYTHON_BIN}" -c '
import importlib.metadata as m
ver = tuple(int(x) for x in m.version("aiowebostv").split(".")[:3])
assert ver >= (2, 0, 3)
' >/dev/null 2>&1; then
    need_pkg=0
fi

if [ "${need_pkg}" -eq 1 ]; then
    if [ -d "${WEBOSTV_CACHE_DIR}" ] && ls "${WEBOSTV_CACHE_DIR}"/aiowebostv-"${TARGET_AIOWEBOSTV_VERSION}"*.whl >/dev/null 2>&1; then
        log "Installing aiowebostv==${TARGET_AIOWEBOSTV_VERSION} from local cache..."
        if install_from_dir "${WEBOSTV_CACHE_DIR}"; then
            need_pkg=0
        else
            log "WARNING: Cached install failed; attempting online download."
        fi
    fi
fi

if [ "${need_pkg}" -eq 1 ]; then
    TMP_DIR="$(mktemp -d /tmp/ha-lts-webostv.XXXXXX 2>/dev/null || true)"
    if [ -z "${TMP_DIR}" ] || [ ! -d "${TMP_DIR}" ]; then
        log "ERROR: Unable to create temporary directory."
        exit 1
    fi
    trap 'rm -rf "${TMP_DIR}"' EXIT INT TERM

    log "Downloading aiowebostv==${TARGET_AIOWEBOSTV_VERSION}..."
    if ! "${PIP_BIN}" download --dest "${TMP_DIR}" "aiowebostv==${TARGET_AIOWEBOSTV_VERSION}" >/dev/null 2>&1; then
        log "WARNING: Failed to download aiowebostv==${TARGET_AIOWEBOSTV_VERSION} (offline?); deferring."
        exit 12
    fi

    if mkdir -p "${WEBOSTV_CACHE_DIR}" 2>/dev/null && [ -w "${WEBOSTV_CACHE_DIR}" ]; then
        cp "${TMP_DIR}"/*.whl "${WEBOSTV_CACHE_DIR}/" 2>/dev/null || true
    fi

    if ! install_from_dir "${TMP_DIR}"; then
        log "ERROR: Failed to install aiowebostv==${TARGET_AIOWEBOSTV_VERSION}."
        exit 1
    fi
fi

# 3. Backup original webostv component and apply backport files
if [ -d "${TARGET_DIR}" ] && [ ! -d "${TARGET_DIR}.ha-lts.bak" ]; then
    cp -a "${TARGET_DIR}" "${TARGET_DIR}.ha-lts.bak" || exit 1
fi

rm -rf "${TARGET_DIR}"
mkdir -p "${TARGET_DIR}"
cp -a "${ASSETS_DIR}/." "${TARGET_DIR}/" || {
    if [ -d "${TARGET_DIR}.ha-lts.bak" ]; then
        rm -rf "${TARGET_DIR}"
        cp -a "${TARGET_DIR}.ha-lts.bak" "${TARGET_DIR}"
    fi
    exit 1
}

# 4. Compile-check all Python files in webostv
if ! "${PYTHON_BIN}" -m compileall -q "${TARGET_DIR}"; then
    log "ERROR: compileall failed for ${TARGET_DIR}; rolling back."
    if [ -d "${TARGET_DIR}.ha-lts.bak" ]; then
        rm -rf "${TARGET_DIR}"
        cp -a "${TARGET_DIR}.ha-lts.bak" "${TARGET_DIR}"
    fi
    exit 1
fi

touch "${MARKER_FILE}"
log "Patched webostv (HA 2026.12.3 backport) + aiowebostv ${TARGET_AIOWEBOSTV_VERSION}."
exit 0
