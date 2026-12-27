#!/bin/sh
# 01-alpine-os.sh — Alpine 3.22.x security updates & CA certificate refresh.
# Exit codes: 0=APPLIED, 10=ALREADY_PATCHED, 11=SKIPPED, 12=OFFLINE_DEFERRED, 1=FAILED

set -u

STAMP_DIR="/var/lib/ha-lts"
STAMP_FILE="${STAMP_DIR}/alpine-os.stamp"
MAX_AGE_DAYS="${HA_LTS_APK_MAX_AGE_DAYS:-7}"

log() {
    printf '[ha-lts:01-alpine] %s\n' "$1"
}

if [ "${HA_LTS_DRY_RUN:-0}" = "1" ]; then
    log "DRY RUN: would run apk update && apk upgrade --no-cache"
    exit 11
fi

if [ -f "${STAMP_FILE}" ]; then
    now=$(date +%s)
    stamp_ts=$(cat "${STAMP_FILE}" 2>/dev/null || echo 0)
    max_age_sec=$((MAX_AGE_DAYS * 86400))
    age=$((now - stamp_ts))
    if [ "${age}" -ge 0 ] && [ "${age}" -lt "${max_age_sec}" ]; then
        log "Alpine OS packages refreshed within ${MAX_AGE_DAYS}d; skipping."
        exit 10
    fi
fi

log "Updating Alpine package index..."
if ! apk update >/dev/null 2>&1; then
    log "WARNING: apk update failed (host offline or mirror unreachable); deferring."
    exit 12
fi

log "Upgrading Alpine 3.22.x packages (OpenSSL, musl, ca-certificates)..."
if ! apk upgrade --no-cache; then
    log "ERROR: apk upgrade failed."
    exit 1
fi

if command -v update-ca-certificates >/dev/null 2>&1; then
    update-ca-certificates >/dev/null 2>&1 || true
fi

mkdir -p "${STAMP_DIR}" 2>/dev/null || true
date +%s > "${STAMP_FILE}" 2>/dev/null || true

log "Alpine OS & CA certificates updated."
exit 0
