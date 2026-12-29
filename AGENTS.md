# AGENTS.md — `HA 2025.11 LTS` (`ha-2025-11-lts`) Project Blueprint & Engineering Log

> **Living Document & Consistency Rules:**
> - Keep this file updated automatically whenever patches, toggles, dependencies, CI workflows, or verification tests change. It serves both as agent orientation and as a complete regeneration blueprint if the repository ever needs to be recreated from scratch.
> - **Full-Repo Consistency Check:** Whenever renaming options, changing default toggles, or bumping package versions, grep the entire repository (`README.md`, `CHANGELOG.md`, `AGENTS.md`, `docker-compose.example.yml`, `CONTRIBUTING.md`, `docs/`) and update every stale reference before committing.
> - **Mandatory Pre-Push Docker Test Rule:** Before pushing any code, patch, dependency, or Docker/CI change to `main`, **always build the Docker image locally (`Dockerfile`) and run both `/opt/ha-lts/verify.py` and a live local Home Assistant container instance** (with a temporary `/config` volume), verifying `HTTP 200` on `/` and zero `ERROR`/`CRITICAL`/`Traceback` lines in `docker logs`. Clean up the temporary container, `/config` directory, and test image afterwards.

---

## 1. Mission & Target Environment

- **Repository:** `https://github.com/mehulboricha/ha-2025-11-lts` (MIT License)
- **Published Container Image:** `ghcr.io/mehulboricha/ha-2025-11-lts:latest`, multi-arch (`linux/arm/v7`, `linux/amd64`), public GHCR package (older versions pruned after each successful push).
- **Target Base Image:** `ghcr.io/mehulboricha/ha-2025-11-base:latest` (mirrored from `ghcr.io/home-assistant/home-assistant:2025.11.3` via `.github/workflows/mirror-base.yml` so rebuilds are independent of upstream GHCR retention).
- **Target Runtime:** `linux/arm/v7` (`armv7l`, Raspberry Pi 2 / 3), Alpine Linux `3.22.x` (`musl`), Python `3.13.9`, `s6-overlay`.
- **Superseded Repositories (both carry deprecation banners pointing here):**
  - `https://github.com/mehulboricha/ha-2025-11-orjson-patch` (`orjson` -> `meteorjson` `3.13.0` `armv7l` wheel + `s6-overlay` hook; releases `v1.0.0` host the prebuilt `armv7l` wheel)
  - `https://github.com/mehulboricha/ha-2025-11-webostv-fix` (HACS custom component backport of HA `2026.12.3` `webostv` + `aiowebostv==2.0.3`, Apache 2.0)

---

## 2. Architecture & Design Decisions

### Dual Deployment From One Shared Core (Zero Duplication)
- **Option 1 — Pre-Baked `Dockerfile` & GHCR Image (Primary in README):** `Dockerfile` runs `sh /opt/ha-lts/apply-patches.sh` (explicit `sh` bypasses `with-contenv` because `/run/s6/container_environment` does not exist at `docker build` time), sets `HA_LTS_FAIL_OPEN=0`, bakes `tests/verify.py` into `/opt/ha-lts/verify.py`, and cleans build caches + `*.ha-lts.bak` files.
- **Option 2 — `s6-overlay` Runtime Auto-Patch:** Mount `apply-patches.sh` -> `/etc/cont-init.d/99-ha-lts-patch:ro` and `patches/` -> `/opt/ha-lts/patches:ro`, with `/config/.ha-lts-cache` for persistent wheel caching. `apply-patches.sh` uses `#!/command/with-contenv sh`.
- **Exit Code Contract** between `apply-patches.sh` and `patches/[0-9][0-9]-*`:
  - `0` -> `APPLIED`
  - `10` -> `ALREADY_PATCHED` (idempotent fast-skip, `<1s` on restarts)
  - `11` -> `SKIPPED` (arch mismatch, dry-run, or env toggle)
  - `12` -> `OFFLINE_DEFERRED` (network/mirror unreachable, non-fatal)
  - any other non-zero -> `FAILED` (aborts if `HA_LTS_FAIL_OPEN=0`; logs loud `[ERROR]` and continues HA boot if `HA_LTS_FAIL_OPEN=1`)

### Environment Toggles (`apply-patches.sh`)
- `HA_LTS_SKIP_ALPINE=0|1` (default `0`)
- `HA_LTS_SKIP_ORJSON=0|1` (default `0`)
- `HA_LTS_SKIP_CORE_CVES=0|1` (default `0`; gates `03`–`06`)
- `HA_LTS_UPGRADE_AIOHTTP=0|1` (default `1`)
- `HA_LTS_SKIP_WEBOSTV=0|1` (default `0`)
- `HA_LTS_SKIP_CORE_DEPS=0|1` (default `0`)
- `HA_LTS_SKIP_NATIVE_DEPS=0|1` (default `0`)
- `HA_LTS_APK_MAX_AGE_DAYS=7` (marker stored at `/var/lib/ha-lts/alpine-os.stamp` inside container layer)
- `HA_LTS_CACHE_DIR=/config/.ha-lts-cache`
- `HA_LTS_DRY_RUN=0|1` (default `0`)
- `HA_LTS_FAIL_OPEN=1` (`1` at runtime, `0` in `Dockerfile`)

---

## 3. Patch Modules & Exact `2025.11.3` Implementation Details

1. **`patches/01-alpine-os.sh` — Alpine 3.22 OS & CA Refresh**
   - Runs `apk update && apk upgrade --no-cache` + `update-ca-certificates`.
   - Updates base OpenSSL (`3.5.4` -> `3.5.10+`, fixing 32-bit `CVE-2026-31789`), `musl`, and CA bundle.
   - Uses `/var/lib/ha-lts/alpine-os.stamp` so container restarts skip within `HA_LTS_APK_MAX_AGE_DAYS`, while fresh container layers refresh automatically.

2. **`patches/02-orjson-meteorjson.sh` — `orjson` -> `meteorjson==3.13.0`**
   - Fixes `CVE-2026-111182`, `CVE-2026-111186`, `CVE-2026-111189`, `CVE-2026-120505`, `CVE-2026-120506`.
   - Pinned wheels & SHA-256 checksums (hosted at `https://github.com/mehulboricha/ha-2025-11-orjson-patch/releases/download/v1.0.0`):
     - `meteorjson-3.13.0-cp313-cp313-musllinux_1_2_armv7l.whl`: `6246f2f5ef19e656a45e0925a40bdc810dce743c50657cf163b21a00f6a5e3a0`
     - `meteorjson_orjson-0.1.0-py3-none-any.whl`: `a6fb3a285d6a8388b5aaf9de3ff721acedcb3b195a98c9767f4ede9998e6db40`
   - Checks bundled `patches/assets/wheels/` first, then `${HA_LTS_CACHE_DIR}/wheels` and legacy `/config/.orjson-patch-wheels`.
   - Installs `--no-deps --no-index` via `uv` (or `pip`), preserving `orjson-3.11.3.dist-info`. On `x86_64`/`aarch64`, downloads and caches PyPI's `meteorjson==3.13.0` `musllinux` wheels so all architectures are patched.

3. **`patches/03-cve-2026-64824-backup-restore.py` — Backup Restore Symlink RCE**
   - Backports `home-assistant/core` PR `#172252` (`1e457600f1093c15e1325742d03e2b76498c79c1`) into `/usr/src/homeassistant/homeassistant/backup_restore.py`.
   - **2025.11.3 difference:** `2025.11.3` calls `ostf.extractall(..., members=securetar.secure_path(ostf), filter="fully_trusted")` and `istf.extractall(..., members=securetar.secure_path(istf), filter="fully_trusted")` (not `ostf.tar.extractall`). Both are replaced with `filter="tar"` (PEP 706) and verified via `ast.parse`.

4. **`patches/04-cve-2026-64825-backup-upload.py` — Backup Upload Path Traversal**
   - Backports `home-assistant/core` PR `#172368` (`567fe858289876b68b8162a77bd46e1e1af79752`) into `homeassistant/components/backup/{models.py,util.py,backup.py,manager.py}`.
   - **2025.11.3 difference:** `InvalidBackupFilename` does not exist in `2025.11.3`'s `models.py`, and the local agent class in `backup.py` is `CoreLocalBackupAgent`. Adds `InvalidBackupFilename(BackupReaderWriterError)` with `error_code = "invalid_backup_filename"`, enforces `PureWindowsPath(name).name == name` in `read_backup()`, and enforces `candidate.parent == self._backup_dir` in `CoreLocalBackupAgent.get_new_backup_path()`.

5. **`patches/05-cve-2026-91129-redirect-ssrf.py` — Shared HTTP Client Redirect SSRF**
   - Backports `home-assistant/core` PR `#162941` (`0f3c7ca2772b605c0f3c09c88f35e527ea6ea560` / `815c708d19aa0c7f59f9ee318b613a5e481a42b3`) into `homeassistant/helpers/aiohttp_client.py`.
   - Verified `aiohttp==3.13.2` in `2025.11.3` already supports `ClientMiddlewareType`, `ClientHandlerType`, and `ClientSession(..., middlewares=...)`.
   - Adds `SSRFRedirectError`, `_ssrf_redirect_middleware`, `_is_ssrf_address`, `_async_is_blocked_host`, and `HomeAssistantTCPConnector.async_resolve_host`.

6. **`patches/06-cve-2026-91131-ssdp-ssrf.sh` — SSDP & UPnP SSRF**
   - Fixes `CVE-2026-91131` and `CVE-2026-75515` by upgrading `async-upnp-client` from `0.46.0` to `0.49.2` (pure Python `py3-none-any.whl`, pulls `python-didl-lite~=1.5.0`).
   - Verified zero `pip check` conflicts and clean imports across `ssdp`, `upnp`, `dlna_dmr`, `dlna_dms`, `samsungtv`, `yeelight`.

7. **`patches/07-aiohttp-optional.sh` — `aiohttp==3.14.4` Security Bump**
   - Enabled by default (`HA_LTS_UPGRADE_AIOHTTP=1`). Installs `aiohttp==3.14.4` (`cp313-cp313-musllinux_1_2_armv7l`) and `yarl==1.25.1` (`cp313-cp313-musllinux_1_2_armv7l`), fixing 20+ `PYSEC-2026-*` CVEs.
   - Note: `homeassistant 2025.11.3` `METADATA` pins `aiohttp==3.13.2` and `yarl==1.22.0`, so `pip check` reports those two expected mismatches (handled in `tests/verify.py`).

8. **`patches/08-webostv-fix.sh` — LG webOS TV (`2026.12.3`) + `aiowebostv==2.0.3`**
   - Installs `aiowebostv==2.0.3` (pure Python) and replaces `homeassistant/components/webostv/` with the `2026.12.3` backport from `patches/assets/webostv/` (originally from `ha-2025-11-webostv-fix`, Apache 2.0, with `2025.11` Core shims documented in `patches/assets/webostv/BACKPORT_NOTES.md`).
   - Compile-checks with `python3 -m compileall -q` and rolls back from `.ha-lts.bak` on failure.

9. **`patches/09-core-deps-security.sh` — Pure-Python Core/Transport & Auth Security Bumps**
   - Upgrades `urllib3==2.8.0`, `anyio==4.14.2`, `werkzeug==3.1.9`, `authlib==1.9.1`, `PyJWT==2.15.1` (`CVE-2026-102268`), and `certifi==2026.11.20` (`CVE-2026-144304`), cached in `${HA_LTS_CACHE_DIR}/wheels/core-deps`. Note: `homeassistant 2025.11.3` `METADATA` pins `PyJWT==2.10.1` (handled in `tests/verify.py`).

10. **`patches/10-native-deps-security.sh` — Prebuilt Native Security Bumps**
    - `wheel-builder/Dockerfile` + `.github/workflows/build-native-wheels.yml` (auto-runs on changes to `wheel-builder/Dockerfile` or `workflow_dispatch`) compile `Brotli==1.2.1` (`CVE-2026-111497`), `pillow==13.0.0` (`CVE-2026-112393`), and `cryptography==46.0.7` (`CVE-2026-26007`, satisfies `pyopenssl 25.3.0`'s `<47,>=45.0.7`) for `armv7l` and `x86_64`, publishing `native-wheels-<arch>.tar.gz` to the `native-wheels` GitHub Release.
    - `10-native-deps-security.sh` checks `/opt/ha-lts/native-wheels`, `${HA_LTS_CACHE_DIR}/wheels/native/<arch>`, or downloads from `native-wheels` release (offline-resilient, returns `12` if unavailable). Note: `homeassistant 2025.11.3` `METADATA` pins `cryptography==46.0.2` and `Pillow==12.0.0` (handled in `tests/verify.py`).

---

## 4. Shared Python Patching Helper (`patches/_patch_utils.py`)

- All Core Python patches (`03`, `04`, `05`) must use `replace_exact_once()` (never `sed`), `atomic_write_and_verify()` (`.ha-lts.bak` backup, temp file in target dir + `os.replace`, `py_compile.compile(..., doraise=True)`, automatic rollback on failure), and AST/structural idempotency checks.

---

## 5. Verification & CI/CD

- **Verification Suite (`tests/verify.py`):** Runs real functional & exploit-regression PoCs:
  1. `orjson is meteorjson` (`3.13.0`) + XXH3 colliding keys + microsecond padding + deep nesting (runs on all architectures).
  2. `CVE-2026-64824` PoC: crafted tar symlink (`pwn -> /tmp`) rejected with `tarfile.FilterError`.
  3. `CVE-2026-64825` PoC: crafted `./backup.json` `name` traversal rejected with `InvalidBackupFilename` in both `read_backup()` and `CoreLocalBackupAgent.get_new_backup_path()`.
  4. `CVE-2026-91129` PoC: local `aiohttp.web.TestServer` confirming cross-origin loopback/DNS-rebinding redirects raise `SSRFRedirectError` while direct loopback and relative redirects return `200`.
  5. `CVE-2026-91131` & `CVE-2026-75515` PoC: `is_valid_location()` + `client_factory._ipv6_hosts_match`.
  6. Alpine TLS (`OpenSSL 3.5.10+`), CA certs, `aiohttp >= 3.14.4`, and `pip check`.
  7. `aiowebostv >= 2.0.3` and all `homeassistant.components.webostv` modules import cleanly.
  8. `urllib3 >= 2.8.0`, `anyio >= 4.14.2`, `werkzeug >= 3.1.9`, `authlib >= 1.9.1`, `PyJWT >= 2.15.1`, `certifi >= 2026.11.20`, `Brotli >= 1.2.1`, `pillow >= 13.0.0`, and `cryptography >= 46.0.7`.
- **Mandatory Live Home Assistant Boot Smoke Test:** Before pushing any code/patch change, always boot a real local Home Assistant container (`s6-overlay` `/init` + fresh `/config` dir), wait for `http://127.0.0.1:18123/` to return HTTP `200`, verify zero `ERROR`/`CRITICAL`/`Traceback` lines in `docker logs`, and clean up:
  ```sh
  TMP_CFG=$(mktemp -d /tmp/ha-smoke-cfg.XXXXXX)
  docker run -d --name ha-smoke -p 18123:8123 -v "${TMP_CFG}:/config" ha-2025-11-lts:test
  for i in $(seq 1 30); do curl -fsS http://127.0.0.1:18123/ >/dev/null 2>&1 && echo "OK" && break; sleep 2; done
  docker logs ha-smoke 2>&1 | grep -E "ERROR|CRITICAL|Traceback" || true
  docker rm -f ha-smoke && rm -rf "${TMP_CFG}"
  ```
- **GitHub Actions (`.github/workflows/ci.yml`):**
  - Runs on `push` to `main`, `pull_request`, weekly `schedule` (`0 3 * * 0` UTC), and `workflow_dispatch`.
  - `verify-amd64`: native build + `/opt/ha-lts/verify.py` + informational `trivy` & `pip-audit` scans.
  - `verify-armv7`: QEMU `linux/arm/v7` build + full `/opt/ha-lts/verify.py`.
  - `publish-ghcr`: on non-PR runs, builds & pushes `linux/arm/v7,linux/amd64` to `ghcr.io/mehulboricha/ha-2025-11-lts:latest` (`provenance: false`, `sbom: false`) and prunes all older GHCR package versions without the `latest` tag **while preserving all untagged child platform manifests referenced by `:latest`**.
  - **GHCR Multi-Arch Pruning Gotcha:** In a multi-arch OCI index on GHCR, only the top-level index carries the `latest` tag; the per-arch child manifests (`linux/arm/v7`, `linux/amd64`) are untagged. Never prune untagged GHCR versions blindly—always resolve `.manifests[].digest` via `docker buildx imagetools inspect --raw ...:latest` first, abort if empty, preserve those child digests, and verify each child digest resolves post-prune.
- **Additional Docs:** `docs/HARDENING.md` (Tailscale/WireGuard, Cloudflare mTLS, `configuration.yaml` `http:`, Caddy/Nginx headers).

---

## 6. Lifecycle & Scope Boundaries

- **May 2027 Support Cliff:** Alpine 3.22 EOL is **May 1, 2027**; Trail of Bits's `meteorjson` maintenance ends **May 31, 2027**.
- **Out of Scope:** Minified frontend XSS (`CVE-2026-91130`, `CVE-2026-33044`, `CVE-2026-33045`), Companion App CVEs, and Nabu Casa server-side version gates. Always deploy behind LAN/Tailscale/WireGuard/Cloudflare Access.
