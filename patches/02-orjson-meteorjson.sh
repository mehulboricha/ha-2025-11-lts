#!/bin/sh
# 02-orjson-meteorjson.sh — Replace orjson with Trail of Bits meteorjson 3.13.0 on armv7l.
# Fixes: CVE-2026-111182, CVE-2026-111186, CVE-2026-111189, CVE-2026-120505, CVE-2026-120506.
# Exit codes: 0=APPLIED, 10=ALREADY_PATCHED, 11=SKIPPED, 12=OFFLINE_DEFERRED, 1=FAILED

set -u

METEORJSON_VERSION="3.13.0"
METEORJSON_ORJSON_VERSION="0.1.0"
WHEEL_RELEASE_TAG="v1.0.0"

METEORJSON_WHEEL="meteorjson-${METEORJSON_VERSION}-cp313-cp313-musllinux_1_2_armv7l.whl"
METEORJSON_ORJSON_WHEEL="meteorjson_orjson-${METEORJSON_ORJSON_VERSION}-py3-none-any.whl"

METEORJSON_SHA256="6246f2f5ef19e656a45e0925a40bdc810dce743c50657cf163b21a00f6a5e3a0"
METEORJSON_ORJSON_SHA256="a6fb3a285d6a8388b5aaf9de3ff721acedcb3b195a98c9767f4ede9998e6db40"

ORJSON_PATCH_BASE_URL="${ORJSON_PATCH_BASE_URL:-https://github.com/mehulboricha/ha-2025-11-orjson-patch/releases/download/${WHEEL_RELEASE_TAG}}"
CACHE_BASE="${HA_LTS_CACHE_DIR:-/config/.ha-lts-cache}"
WHEEL_DIR="${ORJSON_PATCH_WHEEL_DIR:-${CACHE_BASE}/wheels}"
LEGACY_WHEEL_DIR="/config/.orjson-patch-wheels"

PYTHON_BIN="${PYTHON_BIN:-/usr/local/bin/python3}"
UV_BIN="/usr/local/bin/uv"
PIP_BIN="/usr/local/bin/pip"

log() {
    printf '[ha-lts:02-orjson] %s\n' "$1"
}

verify_sha256() {
    printf '%s  %s\n' "$1" "$2" | sha256sum -c - >/dev/null 2>&1
}

download_file() {
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --connect-timeout 15 --max-time 120 -o "$2" "$1"
    elif command -v wget >/dev/null 2>&1; then
        wget -q -T 30 -O "$2" "$1"
    else
        return 1
    fi
}

# 1. Fast idempotent check
if "${PYTHON_BIN}" -c 'import orjson, meteorjson; assert orjson is meteorjson' >/dev/null 2>&1; then
    log "Already patched (orjson -> meteorjson ${METEORJSON_VERSION})."
    exit 10
fi

# 2. Target architecture check
arch="$(uname -m 2>/dev/null || echo unknown)"
if [ "${arch}" != "armv7l" ]; then
    log "WARNING: Expected armv7l architecture, detected '${arch}'; skipping armv7l wheel."
    exit 11
fi

if [ "${HA_LTS_DRY_RUN:-0}" = "1" ]; then
    log "DRY RUN: would install ${METEORJSON_WHEEL} and ${METEORJSON_ORJSON_WHEEL}"
    exit 11
fi

TMP_DIR="$(mktemp -d /tmp/ha-lts-orjson.XXXXXX 2>/dev/null || true)"
if [ -z "${TMP_DIR}" ] || [ ! -d "${TMP_DIR}" ]; then
    log "ERROR: Unable to create temporary directory."
    exit 1
fi
trap 'rm -rf "${TMP_DIR}"' EXIT INT TERM

resolve_wheel() {
    wheel_name="$1"
    expected_sha="$2"

    for dir in "${WHEEL_DIR}" "${LEGACY_WHEEL_DIR}"; do
        cached_path="${dir}/${wheel_name}"
        if [ -f "${cached_path}" ]; then
            if verify_sha256 "${expected_sha}" "${cached_path}"; then
                log "Using verified cached wheel: ${cached_path}" >&2
                printf '%s' "${cached_path}"
                return 0
            fi
            log "WARNING: SHA-256 mismatch on cached wheel ${cached_path}; ignoring." >&2
        fi
    done

    dl_path="${TMP_DIR}/${wheel_name}"
    dl_url="${ORJSON_PATCH_BASE_URL%/}/${wheel_name}"
    log "Downloading ${wheel_name}..." >&2
    if ! download_file "${dl_url}" "${dl_path}"; then
        log "WARNING: Failed to download ${dl_url} (offline?)." >&2
        return 12
    fi

    if ! verify_sha256 "${expected_sha}" "${dl_path}"; then
        log "ERROR: SHA-256 verification failed for ${wheel_name}" >&2
        rm -f "${dl_path}"
        return 1
    fi

    if mkdir -p "${WHEEL_DIR}" 2>/dev/null && [ -w "${WHEEL_DIR}" ]; then
        cp "${dl_path}" "${WHEEL_DIR}/${wheel_name}.tmp" 2>/dev/null && \
            mv -f "${WHEEL_DIR}/${wheel_name}.tmp" "${WHEEL_DIR}/${wheel_name}" 2>/dev/null || \
            rm -f "${WHEEL_DIR}/${wheel_name}.tmp" 2>/dev/null || true
    fi

    printf '%s' "${dl_path}"
    return 0
}

METEORJSON_WHL_PATH="$(resolve_wheel "${METEORJSON_WHEEL}" "${METEORJSON_SHA256}")"
rc=$?
[ "${rc}" -ne 0 ] && exit "${rc}"

COMPAT_WHL_PATH="$(resolve_wheel "${METEORJSON_ORJSON_WHEEL}" "${METEORJSON_ORJSON_SHA256}")"
rc=$?
[ "${rc}" -ne 0 ] && exit "${rc}"

log "Installing ${METEORJSON_WHEEL} and ${METEORJSON_ORJSON_WHEEL}..."
if [ -x "${UV_BIN}" ]; then
    if ! "${UV_BIN}" pip install --system --no-deps --no-index "${METEORJSON_WHL_PATH}" "${COMPAT_WHL_PATH}"; then
        "${PIP_BIN}" install --no-deps --no-index --no-cache-dir "${METEORJSON_WHL_PATH}" "${COMPAT_WHL_PATH}" || exit 1
    fi
elif [ -x "${PIP_BIN}" ]; then
    "${PIP_BIN}" install --no-deps --no-index --no-cache-dir "${METEORJSON_WHL_PATH}" "${COMPAT_WHL_PATH}" || exit 1
else
    log "ERROR: Neither uv nor pip found."
    exit 1
fi

if ! "${PYTHON_BIN}" -c 'import orjson, meteorjson; assert orjson is meteorjson; assert orjson.loads(orjson.dumps({"ok": True})) == {"ok": True}' >/dev/null 2>&1; then
    log "ERROR: Post-install sanity check failed."
    exit 1
fi

log "Patched orjson -> meteorjson ${METEORJSON_VERSION}."
exit 0
