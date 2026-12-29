#!/command/with-contenv sh
# shellcheck shell=sh
# Unified LTS security & OS hardening orchestrator for Home Assistant 2025.11.3.
# Runs via s6-overlay (/etc/cont-init.d/99-ha-lts-patch) or at Docker build time.

set -u

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" 2>/dev/null && pwd)
if [ -d "${SCRIPT_DIR}/patches" ]; then
    DEFAULT_PATCH_DIR="${SCRIPT_DIR}/patches"
else
    DEFAULT_PATCH_DIR="/opt/ha-lts/patches"
fi

HA_LTS_PATCH_DIR="${HA_LTS_PATCH_DIR:-${DEFAULT_PATCH_DIR}}"
HA_LTS_CACHE_DIR="${HA_LTS_CACHE_DIR:-/config/.ha-lts-cache}"
HA_LTS_APK_MAX_AGE_DAYS="${HA_LTS_APK_MAX_AGE_DAYS:-7}"

HA_LTS_SKIP_ALPINE="${HA_LTS_SKIP_ALPINE:-0}"
HA_LTS_SKIP_ORJSON="${HA_LTS_SKIP_ORJSON:-0}"
HA_LTS_SKIP_CORE_CVES="${HA_LTS_SKIP_CORE_CVES:-0}"
HA_LTS_UPGRADE_AIOHTTP="${HA_LTS_UPGRADE_AIOHTTP:-1}"
HA_LTS_SKIP_WEBOSTV="${HA_LTS_SKIP_WEBOSTV:-0}"
HA_LTS_SKIP_CORE_DEPS="${HA_LTS_SKIP_CORE_DEPS:-0}"
HA_LTS_SKIP_NATIVE_DEPS="${HA_LTS_SKIP_NATIVE_DEPS:-0}"
HA_LTS_DRY_RUN="${HA_LTS_DRY_RUN:-0}"
HA_LTS_FAIL_OPEN="${HA_LTS_FAIL_OPEN:-1}"

PYTHON_BIN="${PYTHON_BIN:-/usr/local/bin/python3}"

export HA_LTS_CACHE_DIR HA_LTS_APK_MAX_AGE_DAYS HA_LTS_DRY_RUN PYTHON_BIN

log() {
    printf '[ha-lts] %s\n' "$1"
}

if [ ! -d "${HA_LTS_PATCH_DIR}" ]; then
    log "ERROR: Patch directory not found: ${HA_LTS_PATCH_DIR}"
    if [ "${HA_LTS_FAIL_OPEN}" = "1" ]; then
        log "WARNING: HA_LTS_FAIL_OPEN=1; continuing Home Assistant startup."
        exit 0
    fi
    exit 1
fi

# Ensure cache directory exists if parent is writable (ignore if read-only/missing)
if [ "${HA_LTS_DRY_RUN}" != "1" ]; then
    mkdir -p "${HA_LTS_CACHE_DIR}" 2>/dev/null || true
fi

SUMMARY_ROWS=""
FAILED_COUNT=0
TOTAL_START=$(date +%s)

append_row() {
    _id="$1"
    _cves="$2"
    _status="$3"
    _elapsed="$4"
    _line=$(printf '%-32s | %-26s | %-16s | %ss' "${_id}" "${_cves}" "${_status}" "${_elapsed}")
    if [ -z "${SUMMARY_ROWS}" ]; then
        SUMMARY_ROWS="${_line}"
    else
        SUMMARY_ROWS="${SUMMARY_ROWS}
${_line}"
    fi
}

patch_cves() {
    case "$1" in
        01-alpine-os*)              echo "CVE-2026-31789, OpenSSL/CA" ;;
        02-orjson-meteorjson*)      echo "CVE-2026-111182..120506" ;;
        03-cve-2026-64824*)         echo "CVE-2026-64824" ;;
        04-cve-2026-64825*)         echo "CVE-2026-64825" ;;
        05-cve-2026-91129*)         echo "CVE-2026-91129" ;;
        06-cve-2026-91131*)         echo "CVE-2026-91131, 75515" ;;
        07-aiohttp-optional*)       echo "aiohttp 3.14.4" ;;
        08-webostv-fix*)            echo "LG webOS TV 2026.12.3 fix" ;;
        09-core-deps-security*)     echo "urllib3/anyio/werkzeug/authlib" ;;
        10-native-deps-security*)   echo "Brotli/pillow/cryptography" ;;
        *)                          echo "-" ;;
    esac
}

should_skip_patch() {
    case "$1" in
        01-alpine-os*)
            [ "${HA_LTS_SKIP_ALPINE}" = "1" ] && return 0 ;;
        02-orjson-meteorjson*)
            [ "${HA_LTS_SKIP_ORJSON}" = "1" ] && return 0 ;;
        03-*|04-*|05-*|06-*)
            [ "${HA_LTS_SKIP_CORE_CVES}" = "1" ] && return 0 ;;
        07-aiohttp-optional*)
            [ "${HA_LTS_UPGRADE_AIOHTTP}" != "1" ] && return 0 ;;
        08-webostv-fix*)
            [ "${HA_LTS_SKIP_WEBOSTV}" = "1" ] && return 0 ;;
        09-core-deps-security*)
            [ "${HA_LTS_SKIP_CORE_DEPS}" = "1" ] && return 0 ;;
        10-native-deps-security*)
            [ "${HA_LTS_SKIP_NATIVE_DEPS}" = "1" ] && return 0 ;;
    esac
    return 1
}

log "Starting ha-2025-11-lts (dry_run=${HA_LTS_DRY_RUN}, fail_open=${HA_LTS_FAIL_OPEN})"

for patch_file in "${HA_LTS_PATCH_DIR}"/[0-9][0-9]-*; do
    [ -e "${patch_file}" ] || continue
    patch_name=$(basename "${patch_file}")
    patch_id="${patch_name%.*}"
    cves=$(patch_cves "${patch_id}")

    if should_skip_patch "${patch_id}"; then
        append_row "${patch_id}" "${cves}" "SKIPPED" "0"
        continue
    fi

    p_start=$(date +%s)
    case "${patch_file}" in
        *.sh)
            sh "${patch_file}"
            rc=$?
            ;;
        *.py)
            "${PYTHON_BIN}" "${patch_file}"
            rc=$?
            ;;
        *)
            log "WARNING: Ignoring unknown patch file type: ${patch_name}"
            continue
            ;;
    esac
    p_end=$(date +%s)
    elapsed=$((p_end - p_start))

    case "${rc}" in
        0)  status="APPLIED" ;;
        10) status="ALREADY_PATCHED" ;;
        11) status="SKIPPED" ;;
        12)
            status="OFFLINE_DEFERRED"
            if [ "${HA_LTS_FAIL_OPEN}" != "1" ]; then
                FAILED_COUNT=$((FAILED_COUNT + 1))
            fi
            ;;
        *)
            status="FAILED"
            FAILED_COUNT=$((FAILED_COUNT + 1))
            ;;
    esac

    append_row "${patch_id}" "${cves}" "${status}" "${elapsed}"
done

TOTAL_END=$(date +%s)
TOTAL_ELAPSED=$((TOTAL_END - TOTAL_START))

printf '\n'
printf '==================== ha-2025-11-lts Patch Summary (%ss) ====================\n' "${TOTAL_ELAPSED}"
printf '%-32s | %-26s | %-16s | %s\n' "PATCH" "CVE(S)" "STATUS" "TIME"
printf '%s\n' "---------------------------------+----------------------------+------------------+------"
printf '%s\n' "${SUMMARY_ROWS}"
printf '==========================================================================\n\n'

if [ "${FAILED_COUNT}" -gt 0 ]; then
    log "======================================================================"
    log "ERROR: ${FAILED_COUNT} patch(es) FAILED!"
    if [ "${HA_LTS_FAIL_OPEN}" = "1" ]; then
        log "WARNING: HA_LTS_FAIL_OPEN=1; allowing Home Assistant to start."
        log "======================================================================"
        exit 0
    fi
    log "ERROR: HA_LTS_FAIL_OPEN=0; aborting startup."
    log "======================================================================"
    exit 1
fi

exit 0
