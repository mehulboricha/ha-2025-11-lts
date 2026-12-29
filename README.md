# HA 2025.11 LTS (`ha-2025-11-lts`)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/mehulboricha/ha-2025-11-lts/actions/workflows/ci.yml/badge.svg)](https://github.com/mehulboricha/ha-2025-11-lts/actions/workflows/ci.yml)
[![GHCR](docs/badges/ghcr.svg)](https://github.com/mehulboricha/ha-2025-11-lts/pkgs/container/ha-2025-11-lts)
[![Target](docs/badges/target.svg)](https://github.com/home-assistant/core/releases/tag/2025.11.3)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](CONTRIBUTING.md)

Unified, modular Long-Term Support (LTS) security, OS hardening, and integration compatibility patchset for **`ghcr.io/home-assistant/home-assistant:2025.11.3`** (`linux/arm/v7`, Raspberry Pi 2 / 3), consolidating and superseding [`ha-2025-11-orjson-patch`](https://github.com/mehulboricha/ha-2025-11-orjson-patch) and [`ha-2025-11-webostv-fix`](https://github.com/mehulboricha/ha-2025-11-webostv-fix).

Home Assistant `2025.12` dropped 32-bit ARM (`armv7l`) support, making `2025.11.3` the final official 32-bit container release. `ha-2025-11-lts` keeps `2025.11.3` hardened with:
- **Alpine 3.22.x** security updates (OpenSSL, `musl`, `ca-certificates`)
- **`orjson` → `meteorjson` 3.13.0** drop-in replacement
- **Backported Home Assistant Core CVE fixes** (using AST/anchored Python patching with `py_compile` verification and automatic rollback)
- **Upgraded `async-upnp-client` (`0.49.2`)** for SSDP & UPnP SSRF protection
- **Upgraded `aiohttp` (`3.14.4`)** (`cp313-musllinux_1_2_armv7l`, fixing 20+ `PYSEC-2026-*` CVEs)
- **Upgraded Core/transport deps** (`urllib3 2.8.0`, `anyio 4.14.2`, `werkzeug 3.1.9`, `authlib 1.9.1`, `PyJWT 2.15.1`, `certifi 2026.11.20`)
- **Compiled & upgraded native security deps** (`Brotli 1.2.1`, `pillow 13.0.0`, `cryptography 46.0.7`) in the pre-baked GHCR image
- **Backported LG webOS TV (`2026.12.3`) + `aiowebostv==2.0.3`** for modern LG TV pairing
- **Offline-resilient, fail-open** `s6-overlay` boot hook or pre-baked multi-arch GHCR image (`ghcr.io/mehulboricha/ha-2025-11-lts:latest`)

---

## Security Coverage Table

| CVE ID(s) | Component | Upstream Fix Version | Patch Module | Default Status |
| :--- | :--- | :--- | :--- | :--- |
| `CVE-2026-31789` (OpenSSL 32-bit) & OS/CA | Alpine Linux 3.22.x (`openssl`, `musl`, `ca-certificates`) | Alpine `3.22.x` latest | [`01-alpine-os.sh`](patches/01-alpine-os.sh) | Enabled |
| `CVE-2026-111182`, `CVE-2026-111186`, `CVE-2026-111189`, `CVE-2026-120505`, `CVE-2026-120506` | `orjson` → `meteorjson==3.13.0` + `meteorjson-orjson==0.1.0` | HA `2026.12.2` (PR `#197772`) | [`02-orjson-meteorjson.sh`](patches/02-orjson-meteorjson.sh) | Enabled |
| `CVE-2026-64824` | `homeassistant/backup_restore.py` (PEP 706 `filter="tar"`) | HA Core PR `#172252` (`1e457600`) | [`03-cve-2026-64824-backup-restore.py`](patches/03-cve-2026-64824-backup-restore.py) | Enabled |
| `CVE-2026-64825` | `homeassistant/components/backup/` (`InvalidBackupFilename` path traversal guard) | HA Core PR `#172368` (`567fe858`) | [`04-cve-2026-64825-backup-upload.py`](patches/04-cve-2026-64825-backup-upload.py) | Enabled |
| `CVE-2026-91129` | `homeassistant/helpers/aiohttp_client.py` (`_ssrf_redirect_middleware`) | HA Core PR `#162941` (`0f3c7ca2`, `815c708d`) | [`05-cve-2026-91129-redirect-ssrf.py`](patches/05-cve-2026-91129-redirect-ssrf.py) | Enabled |
| `CVE-2026-91131`, `CVE-2026-75515` | `async-upnp-client` (`0.49.2`: `is_valid_location` + UPnP service URL validation) | `async-upnp-client >= 0.48.1` | [`06-cve-2026-91131-ssdp-ssrf.sh`](patches/06-cve-2026-91131-ssdp-ssrf.sh) | Enabled |
| `aiohttp` <= `3.14.3` | `aiohttp==3.14.4` (`cp313-musllinux_1_2_armv7l`) + `yarl==1.25.1` | `aiohttp >= 3.14.4` | [`07-aiohttp-optional.sh`](patches/07-aiohttp-optional.sh) | Enabled (`HA_LTS_UPGRADE_AIOHTTP=1`) |
| LG webOS TV pairing (`403`/`401` / WSS 3001) | `homeassistant/components/webostv` + `aiowebostv==2.0.3` | HA `2026.12.3` | [`08-webostv-fix.sh`](patches/08-webostv-fix.sh) | Enabled |
| Core/transport & Auth CVEs (`CVE-2026-102268`, `CVE-2026-144304`, `PYSEC-2026-*`) | `urllib3==2.8.0`, `anyio==4.14.2`, `werkzeug==3.1.9`, `authlib==1.9.1`, `PyJWT==2.15.1`, `certifi==2026.11.20` | Latest pure-Python | [`09-core-deps-security.sh`](patches/09-core-deps-security.sh) | Enabled |
| Native C/Rust CVEs (`CVE-2026-111497`, `CVE-2026-112393`, `CVE-2026-26007`) | `Brotli==1.2.1`, `pillow==13.0.0`, `cryptography==46.0.7` | Compiled multi-arch | [`10-native-deps-security.sh`](patches/10-native-deps-security.sh) | Enabled (Option 1 image) |

> **Note on `07-aiohttp-optional.sh`:** Home Assistant `2025.11.3` pins `aiohttp==3.13.2` and `yarl==1.22.0` in its package metadata. Upgrading to `3.14.4` (+ `yarl==1.25.1`) is runtime-compatible, though `pip check` will note those two `homeassistant` metadata pins. Enabled by default; set `HA_LTS_UPGRADE_AIOHTTP=0` to keep stock `3.13.2`. Always keep Home Assistant behind network isolation (Tailscale, WireGuard, or Cloudflare Access) as your primary boundary.

---

## Architecture & Deployment

Both deployment modes execute the exact same [`apply-patches.sh`](apply-patches.sh) orchestrator and [`patches/`](patches/) modules:

### Option 1 — Pre-Baked GHCR Image (Recommended / Easiest)

Pull and run the pre-baked hardened multi-arch image (`linux/arm/v7`, `linux/amd64`) published by GitHub Actions — zero boot-time patching and independent of upstream GHCR tag retention:

```yaml
services:
  homeassistant:
    container_name: homeassistant
    image: ghcr.io/mehulboricha/ha-2025-11-lts:latest
    restart: unless-stopped
    privileged: true
    network_mode: host
    volumes:
      - ./config:/config
      - /etc/localtime:/etc/localtime:ro
      - /run/dbus:/run/dbus:ro
```

```sh
docker compose pull && docker compose up -d
```

<details>
<summary>Or build the image yourself from Dockerfile</summary>

```sh
docker buildx build --platform linux/arm/v7 --load -t ha-2025-11-lts:latest .
```

To build without the `aiohttp==3.14.4` bump:

```sh
docker buildx build --platform linux/arm/v7 --build-arg HA_LTS_UPGRADE_AIOHTTP=0 --load -t ha-2025-11-lts:latest .
```

</details>

### Option 2 — Drop-in `s6-overlay` Runtime Auto-Patch (Stock Image)

Mount `apply-patches.sh` and `patches/` into the mirrored `2025.11.3` base image (`ghcr.io/mehulboricha/ha-2025-11-base:latest`). `s6-overlay` runs `/etc/cont-init.d/99-ha-lts-patch` before Home Assistant Core starts. Subsequent container restarts complete in **< 1 second** via idempotency checks, and downloaded wheels are cached in `/config/.ha-lts-cache` for offline container recreates.

See [`docker-compose.example.yml`](docker-compose.example.yml):

```yaml
services:
  homeassistant:
    container_name: homeassistant
    image: ghcr.io/mehulboricha/ha-2025-11-base:latest
    restart: unless-stopped
    privileged: true
    network_mode: host
    volumes:
      - ./config:/config
      - ./apply-patches.sh:/etc/cont-init.d/99-ha-lts-patch:ro
      - ./patches:/opt/ha-lts/patches:ro
      - /etc/localtime:/etc/localtime:ro
      - /run/dbus:/run/dbus:ro
```

Ensure `apply-patches.sh` is executable before starting:

```sh
chmod +x apply-patches.sh
docker compose up -d
```

---

## Configuration Toggles

| Variable | Default | Description |
| :--- | :--- | :--- |
| `HA_LTS_SKIP_ALPINE` | `0` | Set to `1` to skip `01-alpine-os.sh`. |
| `HA_LTS_SKIP_ORJSON` | `0` | Set to `1` to skip `02-orjson-meteorjson.sh`. |
| `HA_LTS_SKIP_CORE_CVES` | `0` | Set to `1` to skip Core CVE patches (`03`–`06`). |
| `HA_LTS_UPGRADE_AIOHTTP` | `1` | Set to `0` to skip `07-aiohttp-optional.sh` (`aiohttp==3.14.4`). |
| `HA_LTS_SKIP_WEBOSTV` | `0` | Set to `1` to skip `08-webostv-fix.sh` (`webostv` 2026.12.3 backport). |
| `HA_LTS_SKIP_CORE_DEPS` | `0` | Set to `1` to skip `09-core-deps-security.sh` (`urllib3`, `anyio`, `werkzeug`, `authlib`, `PyJWT`, `certifi`). |
| `HA_LTS_SKIP_NATIVE_DEPS` | `0` | Set to `1` to skip `10-native-deps-security.sh` (`Brotli`, `pillow`, `cryptography`). |
| `HA_LTS_APK_MAX_AGE_DAYS` | `7` | Days before `01-alpine-os.sh` re-runs `apk upgrade` on container restart. |
| `HA_LTS_CACHE_DIR` | `/config/.ha-lts-cache` | Persistent wheel cache directory. |
| `HA_LTS_DRY_RUN` | `0` | Set to `1` to preview actions without modifying files. |
| `HA_LTS_FAIL_OPEN` | `1` | `1` logs `[ERROR]` on failure/offline and lets Home Assistant start; `0` aborts startup (used in `Dockerfile`). |

---

## Verification

Run the functional & exploit-regression test suite ([`tests/verify.py`](tests/verify.py)) inside your running container (baked into `/opt/ha-lts/verify.py` in the GHCR image, or piped from local):

```sh
# Pre-baked GHCR image (works offline):
docker exec homeassistant /usr/local/bin/python3 /opt/ha-lts/verify.py

# Or from a local repo clone (Option 2):
docker exec -i homeassistant /usr/local/bin/python3 - < tests/verify.py
```

This executes live PoC tests against the patched runtime:
1. `orjson is meteorjson` (`3.13.0`) + XXH3 colliding-key, microsecond padding, and deep-nesting checks
2. `CVE-2026-64824`: Crafted tar symlink escape rejected with `tarfile.FilterError`
3. `CVE-2026-64825`: Crafted `backup.json` `name` traversal rejected with `InvalidBackupFilename`
4. `CVE-2026-91129`: Local `aiohttp` redirect server test confirming loopback redirects raise `SSRFRedirectError` while direct local & relative redirects succeed
5. `CVE-2026-91131` & `CVE-2026-75515`: `is_valid_location()` rejects `localhost`, `*.localhost`, decimal/loopback/metadata IPs while allowing LAN IPv4/IPv6 URLs
6. OpenSSL version, CA certificate bundle loading, `aiohttp >= 3.14.4`, and `pip check`
7. LG webOS TV (`2026.12.3`) backport and `aiowebostv >= 2.0.3`
8. Core/transport, auth & native dependency bumps (`urllib3 >= 2.8.0`, `anyio >= 4.14.2`, `werkzeug >= 3.1.9`, `authlib >= 1.9.1`, `PyJWT >= 2.15.1`, `certifi >= 2026.11.20`, `Brotli >= 1.2.1`, `pillow >= 13.0.0`, `cryptography >= 46.0.7`)

---

## Explicit Scope Boundaries (What This Does NOT Fix)

- **Minified Frontend XSS (`CVE-2026-91130`, `CVE-2026-33044`, `CVE-2026-33045`):** The bundled Home Assistant Frontend (`home-assistant-frontend`) is pre-compiled/minified JS and is not patched here.
- **Companion App CVEs:** Keep the iOS and Android Home Assistant Companion Apps updated from their official app stores.
- **UI Security Banner / Nabu Casa:** Home Assistant's UI warning and Nabu Casa remote access checks evaluate the Core version string (`2025.11.3`).
- **Network Exposure:** Do **not** expose Home Assistant `2025.11.3` directly to the public internet. See the **[Defense-in-Depth Hardening Guide](docs/HARDENING.md)** for Tailscale/WireGuard, Cloudflare Tunnel + mTLS, `configuration.yaml`, and reverse proxy configs.

---

## Lifecycle Warning: May 2027 Support Cliff

- **Alpine Linux 3.22 EOL:** **May 1, 2027**
- **`meteorjson` Maintenance Window:** Trail of Bits's `meteorjson` maintenance commitment ends **May 31, 2027**

Plan your migration to 64-bit hardware (`linux/arm64` or `linux/amd64`) before May 2027.

---

## Migrating from `ha-2025-11-orjson-patch` & `ha-2025-11-webostv-fix`

1. **If switching to the pre-baked GHCR image (Option 1):**
   - Set `image: ghcr.io/mehulboricha/ha-2025-11-lts:latest` in `docker-compose.yml` and remove `./99-patch-orjson:/etc/cont-init.d/99-patch-orjson:ro`.
   - Optionally remove `/config/custom_components/webostv` (and `/config/.orjson-patch-wheels`), since both are now built into the image.
2. **If using the `s6-overlay` runtime auto-patch (Option 2):**
   - Replace the old volume mount in `docker-compose.yml`:
     ```diff
     - - ./99-patch-orjson:/etc/cont-init.d/99-patch-orjson:ro
     + - ./apply-patches.sh:/etc/cont-init.d/99-ha-lts-patch:ro
     + - ./patches:/opt/ha-lts/patches:ro
     ```
   - Existing wheels in `/config/.orjson-patch-wheels` are automatically detected and reused by `02-orjson-meteorjson.sh`.
3. Recreate the container:
   ```sh
   docker compose up -d --force-recreate
   ```

---

## Superseded Repositories

- [`mehulboricha/ha-2025-11-orjson-patch`](https://github.com/mehulboricha/ha-2025-11-orjson-patch) — Consolidated into `02-orjson-meteorjson.sh`.
- [`mehulboricha/ha-2025-11-webostv-fix`](https://github.com/mehulboricha/ha-2025-11-webostv-fix) — Consolidated into `08-webostv-fix.sh`.

---

## License

[MIT](LICENSE)
