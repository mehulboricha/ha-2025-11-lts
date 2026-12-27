# Contributing to `ha-2025-11-lts`

Thank you for helping maintain `ha-2025-11-lts` for the Home Assistant `2025.11.3` (`armv7l`) community!

---

## Ground Rules for Patches

1. **Idempotency is mandatory:** Every module under `patches/` must fast-skip with exit code `10` (`ALREADY_PATCHED`) on subsequent runs.
2. **Exit Code Contract:**
   - `0` — `APPLIED`
   - `10` — `ALREADY_PATCHED`
   - `11` — `SKIPPED` (architecture mismatch, dry-run, or env toggle)
   - `12` — `OFFLINE_DEFERRED` (network/mirror unreachable; must not fail boot)
   - Any other non-zero — `FAILED`
3. **No brittle `sed` hacks:** Python Core patches must use [`patches/_patch_utils.py`](patches/_patch_utils.py) (`replace_exact_once` + `atomic_write_and_verify` with `py_compile` verification and `.ha-lts.bak` rollback) and AST/structural idempotency checks.
4. **Offline resilience:** Any downloaded wheel or package should cache into `${HA_LTS_CACHE_DIR}` and fall back to exit `12` if offline.
5. **Real PoC verification:** Every new CVE or integration fix must include a functional or exploit-regression test in [`tests/verify.py`](tests/verify.py).

---

## Local Testing

Build and run the verification suite locally with Docker:

```sh
# Build locally (native arch)
docker build -t ha-2025-11-lts:test .

# Run verification suite
docker run --rm --entrypoint /usr/local/bin/python3 \
  -v "$PWD/tests/verify.py:/tmp/verify.py:ro" \
  ha-2025-11-lts:test /tmp/verify.py --allow-non-armv7

# Verify idempotency (every applied patch should report ALREADY_PATCHED in ~1s)
docker run --rm --entrypoint /bin/sh ha-2025-11-lts:test -c "sh /opt/ha-lts/apply-patches.sh"
```

If you have QEMU `binfmt_misc` configured for `linux/arm/v7`, you can also test the full `armv7l` build (including `meteorjson`):

```sh
docker buildx build --platform linux/arm/v7 --load -t ha-2025-11-lts:armv7-test .
docker run --rm --platform linux/arm/v7 --entrypoint /usr/local/bin/python3 \
  -v "$PWD/tests/verify.py:/tmp/verify.py:ro" \
  ha-2025-11-lts:armv7-test /tmp/verify.py
```

---

## Pull Request Checklist

- [ ] Patch follows the exit code contract and supports `HA_LTS_DRY_RUN=1`.
- [ ] [`tests/verify.py`](tests/verify.py) includes a real PoC/functional test for the change.
- [ ] [`README.md`](README.md), [`CHANGELOG.md`](CHANGELOG.md), and [`AGENTS.md`](AGENTS.md) are updated to reflect the change.
- [ ] `verify-amd64` and `verify-armv7` CI checks pass.
