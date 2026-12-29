#!/bin/sh
# 09-core-deps-security.sh — Upgrade pure-Python Core/transport deps with 2026 CVE fixes.
# Packages: urllib3==2.8.0, anyio==4.14.2, werkzeug==3.1.9, authlib==1.9.1,
#           PyJWT==2.15.1, certifi==2026.11.20
# Exit codes: 0=APPLIED, 10=ALREADY_PATCHED, 11=SKIPPED, 12=OFFLINE_DEFERRED, 1=FAILED

set -u

URLLIB3_VER="2.8.0"
ANYIO_VER="4.14.2"
WERKZEUG_VER="3.1.9"
AUTHLIB_VER="1.9.1"
PYJWT_VER="2.15.1"
CERTIFI_VER="2026.11.20"

CACHE_BASE="${HA_LTS_CACHE_DIR:-/config/.ha-lts-cache}"
DEPS_CACHE_DIR="${CACHE_BASE}/wheels/core-deps"

PYTHON_BIN="${PYTHON_BIN:-/usr/local/bin/python3}"
UV_BIN="/usr/local/bin/uv"
PIP_BIN="/usr/local/bin/pip"

log() {
    printf '[ha-lts:09-core-deps] %s\n' "$1"
}

if "${PYTHON_BIN}" -c "
import importlib.metadata as m
def v(p): return tuple(int(x) for x in m.version(p).split('.')[:3])
assert v('urllib3') >= (2, 8, 0)
assert v('anyio') >= (4, 14, 2)
assert v('werkzeug') >= (3, 1, 9)
assert v('authlib') >= (1, 9, 1)
assert v('PyJWT') >= (2, 15, 1)
assert v('certifi') >= (2026, 11, 20)
" >/dev/null 2>&1; then
    log "Already patched (urllib3, anyio, werkzeug, authlib, PyJWT, certifi)."
    exit 10
fi

if [ "${HA_LTS_DRY_RUN:-0}" = "1" ]; then
    log "DRY RUN: would upgrade urllib3==${URLLIB3_VER}, anyio==${ANYIO_VER}, werkzeug==${WERKZEUG_VER}, authlib==${AUTHLIB_VER}, PyJWT==${PYJWT_VER}, certifi==${CERTIFI_VER}"
    exit 11
fi

install_from_dir() {
    dir="$1"
    if [ -x "${UV_BIN}" ]; then
        "${UV_BIN}" pip install --system --no-index --find-links "${dir}" \
            "urllib3==${URLLIB3_VER}" "anyio==${ANYIO_VER}" "werkzeug==${WERKZEUG_VER}" \
            "authlib==${AUTHLIB_VER}" "PyJWT==${PYJWT_VER}" "certifi==${CERTIFI_VER}" && return 0
    fi
    if [ -x "${PIP_BIN}" ]; then
        "${PIP_BIN}" install --no-index --no-cache-dir --find-links "${dir}" \
            "urllib3==${URLLIB3_VER}" "anyio==${ANYIO_VER}" "werkzeug==${WERKZEUG_VER}" \
            "authlib==${AUTHLIB_VER}" "PyJWT==${PYJWT_VER}" "certifi==${CERTIFI_VER}" && return 0
    fi
    return 1
}

if [ -d "${DEPS_CACHE_DIR}" ] \
    && ls "${DEPS_CACHE_DIR}"/urllib3-"${URLLIB3_VER}"*.whl >/dev/null 2>&1 \
    && ls "${DEPS_CACHE_DIR}"/anyio-"${ANYIO_VER}"*.whl >/dev/null 2>&1 \
    && ls "${DEPS_CACHE_DIR}"/werkzeug-"${WERKZEUG_VER}"*.whl >/dev/null 2>&1 \
    && ls "${DEPS_CACHE_DIR}"/authlib-"${AUTHLIB_VER}"*.whl >/dev/null 2>&1 \
    && ls "${DEPS_CACHE_DIR}"/pyjwt-"${PYJWT_VER}"*.whl >/dev/null 2>&1 \
    && ls "${DEPS_CACHE_DIR}"/certifi-"${CERTIFI_VER}"*.whl >/dev/null 2>&1; then
    log "Installing core dependency security bumps from local cache..."
    if install_from_dir "${DEPS_CACHE_DIR}"; then
        log "Upgraded urllib3, anyio, werkzeug, authlib, PyJWT, certifi (offline cache)."
        exit 0
    fi
    log "WARNING: Cached install failed; attempting online download."
fi

TMP_DIR="$(mktemp -d /tmp/ha-lts-coredeps.XXXXXX 2>/dev/null || true)"
if [ -z "${TMP_DIR}" ] || [ ! -d "${TMP_DIR}" ]; then
    log "ERROR: Unable to create temporary directory."
    exit 1
fi
trap 'rm -rf "${TMP_DIR}"' EXIT INT TERM

log "Downloading urllib3, anyio, werkzeug, authlib, PyJWT, certifi..."
if ! "${PIP_BIN}" download --dest "${TMP_DIR}" \
    "urllib3==${URLLIB3_VER}" "anyio==${ANYIO_VER}" "werkzeug==${WERKZEUG_VER}" \
    "authlib==${AUTHLIB_VER}" "PyJWT==${PYJWT_VER}" "certifi==${CERTIFI_VER}" >/dev/null 2>&1; then
    log "WARNING: Failed to download core dependency bumps (offline?); deferring."
    exit 12
fi

if mkdir -p "${DEPS_CACHE_DIR}" 2>/dev/null && [ -w "${DEPS_CACHE_DIR}" ]; then
    cp "${TMP_DIR}"/*.whl "${DEPS_CACHE_DIR}/" 2>/dev/null || true
fi

if ! install_from_dir "${TMP_DIR}"; then
    log "ERROR: Failed to install core dependency bumps."
    exit 1
fi

log "Upgraded urllib3=${URLLIB3_VER}, anyio=${ANYIO_VER}, werkzeug=${WERKZEUG_VER}, authlib=${AUTHLIB_VER}, PyJWT=${PYJWT_VER}, certifi=${CERTIFI_VER}."
exit 0
