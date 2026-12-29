# Changelog

All notable changes to `ha-2025-11-lts` will be documented in this file.

## [1.0.0] - 2026-12-27

### Added
- Unified modular LTS security & OS hardening suite for `ghcr.io/home-assistant/home-assistant:2025.11.3` (`linux/arm/v7`).
- `01-alpine-os.sh`: Alpine 3.22.x `apk update && apk upgrade --no-cache` with offline resilience and configurable refresh interval (`HA_LTS_APK_MAX_AGE_DAYS`).
- `02-orjson-meteorjson.sh`: Migrated `orjson` -> `meteorjson==3.13.0` + `meteorjson-orjson==0.1.0` replacement (fixing `CVE-2026-111182`, `CVE-2026-111186`, `CVE-2026-111189`, `CVE-2026-120505`, `CVE-2026-120506`) with persistent wheel caching.
- `03-cve-2026-64824-backup-restore.py`: Backport of `home-assistant/core` PR `#172252` (`filter="tar"` in `homeassistant/backup_restore.py`).
- `04-cve-2026-64825-backup-upload.py`: Backport of `home-assistant/core` PR `#172368` (`InvalidBackupFilename` + path traversal guards in `homeassistant/components/backup/`).
- `05-cve-2026-91129-redirect-ssrf.py`: Backport of `home-assistant/core` PR `#162941` (`_ssrf_redirect_middleware` in `homeassistant/helpers/aiohttp_client.py`).
- `06-cve-2026-91131-ssdp-ssrf.sh`: Upgrades `async-upnp-client` to `0.49.2` (fixing `CVE-2026-91131` and `CVE-2026-75515`) with offline wheel caching and `is_valid_location` verification.
- `07-aiohttp-optional.sh`: `aiohttp==3.14.4` (+ `yarl==1.25.1`) security bump (enabled by default; `HA_LTS_UPGRADE_AIOHTTP=0` to skip).
- `08-webostv-fix.sh`: Backports HA `2026.12.3` LG webOS TV (`webostv`) integration + `aiowebostv==2.0.3` (from `ha-2025-11-webostv-fix`).
- `09-core-deps-security.sh`: Upgrades `urllib3==2.8.0`, `anyio==4.14.2`, `werkzeug==3.1.9`, `authlib==1.9.1`, `PyJWT==2.15.1`, `certifi==2026.11.20`.
- `10-native-deps-security.sh`: Installs prebuilt `Brotli==1.2.1` (`CVE-2026-111497`), `pillow==13.0.0` (`CVE-2026-112393`), and `cryptography==46.0.7` (`CVE-2026-26007`) compiled via `build-native-wheels.yml` (`native-wheels` release).
- Dual deployment via `s6-overlay` (`apply-patches.sh` mounted at `/etc/cont-init.d/99-ha-lts-patch`) and optional multi-stage `Dockerfile`.
- Functional & exploit-regression test suite (`tests/verify.py`, also baked into `/opt/ha-lts/verify.py` in the image).
- Weekly scheduled GHCR rebuilds (`:latest`, automatically pruning older package versions), `trivy` + `pip-audit` CI scans, OCI labels, and [docs/HARDENING.md](docs/HARDENING.md).
