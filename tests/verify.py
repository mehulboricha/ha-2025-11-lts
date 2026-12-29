#!/usr/bin/env python3
"""Functional & exploit-regression verification suite for ha-2025-11-lts."""

from __future__ import annotations

import argparse
import asyncio
from datetime import time
from io import BytesIO
import json
from pathlib import Path
import platform
import socket
import ssl
import subprocess
import sys
import tarfile
import tempfile
from unittest.mock import Mock, patch


def test_orjson_meteorjson() -> None:
    """1. Verify orjson resolves to meteorjson and passes regression checks."""
    import meteorjson
    import orjson

    assert orjson is meteorjson, f"Expected orjson is meteorjson, got {orjson!r}"

    # Colliding XXH3 key hashes
    key_a = bytes.fromhex(
        "e8beac3920044b3e2d41412cf481ad9c6162636465666768696a6b6c6d6e6f70"
    ).decode()
    key_b = bytes.fromhex(
        "e9beac3920044b3e2c41412cf481ad9c6162636465666768696a6b6c6d6e6f70"
    ).decode()
    expected = {key_a: 1, key_b: 2}
    assert orjson.loads(orjson.dumps(expected)) == expected

    # Microsecond zero-padding
    assert orjson.dumps(time(12, 34, 56, 10_000)) == b'"12:34:56.010000"'

    # Deep nesting
    deep = orjson.loads(b"[" * 512 + b"0" + b"]" * 512)
    cur = deep
    for _ in range(512):
        cur = cur[0]
    assert cur == 0
    print(f"[PASS] orjson -> meteorjson ({meteorjson.__version__}) functional & security checks")


def test_cve_2026_64824_backup_restore() -> None:
    """2. PoC test: tar symlink escape in homeassistant.backup_restore must be blocked."""
    from homeassistant import backup_restore

    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        backups_dir = tmp_path / "backups"
        backups_dir.mkdir()
        backup_tar = backups_dir / "evil.tar"
        escape_target = Path("/tmp/ha_lts_cve_64824_escape")
        escape_target.unlink(missing_ok=True)

        with tarfile.open(backup_tar, "w") as tar:
            bjson = json.dumps(
                {"homeassistant": {"version": "0.0.0"}, "compressed": False}
            ).encode()
            info = tarfile.TarInfo(name="./backup.json")
            info.size = len(bjson)
            tar.addfile(info, BytesIO(bjson))

            symlink = tarfile.TarInfo(name="pwn")
            symlink.type = tarfile.SYMTYPE
            symlink.linkname = "/tmp"
            tar.addfile(symlink)

            payload = b"pwned"
            evil = tarfile.TarInfo(name="pwn/ha_lts_cve_64824_escape")
            evil.size = len(payload)
            tar.addfile(evil, BytesIO(payload))

        try:
            with patch(
                "homeassistant.backup_restore.restore_backup_file_content",
                return_value=backup_restore.RestoreBackupFileContent(
                    backup_file_path=backup_tar,
                    password=None,
                    remove_after_restore=False,
                    restore_database=True,
                    restore_homeassistant=True,
                ),
            ):
                raised = False
                try:
                    backup_restore.restore_backup(tmp_path.as_posix())
                except tarfile.FilterError:
                    raised = True
                assert raised, "Expected tarfile.FilterError for symlink escape"
                assert not escape_target.exists(), "Symlink escape wrote outside target!"
        finally:
            escape_target.unlink(missing_ok=True)

    print("[PASS] CVE-2026-64824 PoC: tar symlink escape blocked by filter='tar'")


def test_cve_2026_64825_backup_upload() -> None:
    """3. PoC test: backup.json name traversal must be rejected."""
    from homeassistant.components.backup.backup import CoreLocalBackupAgent
    from homeassistant.components.backup.models import AgentBackup, InvalidBackupFilename
    from homeassistant.components.backup.util import read_backup

    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        for bad_name in ("/tmp/pwned", "../../etc/pwned", "sub/dir", "a\\b", "", ".", ".."):
            tar_path = tmp_path / "bad.tar"
            bjson = json.dumps(
                {
                    "compressed": True,
                    "date": "2025-11-01T00:00:00+00:00",
                    "homeassistant": {"exclude_database": True, "version": "2025.11.3"},
                    "name": bad_name,
                    "protected": False,
                    "slug": "abc123",
                    "type": "partial",
                    "version": 2,
                }
            ).encode()
            with tarfile.open(tar_path, "w") as tar:
                info = tarfile.TarInfo(name="./backup.json")
                info.size = len(bjson)
                tar.addfile(info, BytesIO(bjson))

            raised = False
            try:
                read_backup(tar_path)
            except InvalidBackupFilename:
                raised = True
            assert raised, f"read_backup failed to reject unsafe name {bad_name!r}"

        from types import SimpleNamespace
        agent = SimpleNamespace(_backup_dir=tmp_path)
        evil_backup = AgentBackup(
            addons=[],
            backup_id="abc123",
            date="2025-11-01T00:00:00+00:00",
            database_included=False,
            extra_metadata={},
            folders=[],
            homeassistant_included=True,
            homeassistant_version="2025.11.3",
            name="/tmp/pwned",
            protected=False,
            size=10,
        )
        raised_path = False
        try:
            CoreLocalBackupAgent.get_new_backup_path(agent, evil_backup)  # type: ignore[arg-type]
        except InvalidBackupFilename:
            raised_path = True
        assert raised_path, "get_new_backup_path failed to reject /tmp/pwned"

    print("[PASS] CVE-2026-64825 PoC: backup.json name path traversal blocked")


async def _run_redirect_ssrf_tests() -> None:
    import aiohttp
    from aiohttp import web
    from aiohttp.test_utils import TestServer
    from homeassistant.helpers import aiohttp_client

    async def handle_redirect(request: web.Request) -> web.Response:
        return web.Response(status=307, headers={"Location": request.query["to"]})

    async def handle_ok(request: web.Request) -> web.Response:
        return web.Response(text="ok")

    app = web.Application()
    app.router.add_get("/redirect", handle_redirect)
    app.router.add_get("/ok", handle_ok)

    server = TestServer(app)
    await server.start_server()

    async def _mock_resolve_host(
        self: aiohttp.TCPConnector,
        host: str,
        port: int,
        traces: object = None,
    ) -> list[dict[str, object]]:
        return [
            {
                "hostname": host,
                "host": "127.0.0.1",
                "port": port,
                "family": socket.AF_INET,
                "proto": 6,
                "flags": 0,
            }
        ]

    hass = Mock()
    hass.data = {}
    hass.loop = asyncio.get_running_loop()
    hass.bus = Mock()

    try:
        with (
            patch.object(aiohttp.TCPConnector, "_resolve_host", _mock_resolve_host),
            patch.object(
                aiohttp_client,
                "_async_make_resolver",
                return_value=aiohttp.ThreadedResolver(),
            ),
        ):
            session = aiohttp_client.async_create_clientsession(hass)
            try:
                # 1. Direct loopback -> loopback allowed
                target_ok = str(server.make_url("/ok"))
                resp = await session.get(server.make_url(f"/redirect?to={target_ok}"))
                assert resp.status == 200
                resp.close()

                # 2. External -> relative redirect allowed; external -> loopback blocked
                async def mock_async_resolve(host: str) -> list[dict[str, object]]:
                    addr = "93.184.216.34" if host == "external.example.com" else "127.0.0.1"
                    return [
                        {
                            "hostname": host,
                            "host": addr,
                            "port": 0,
                            "family": socket.AF_INET,
                            "proto": 6,
                            "flags": 0,
                        }
                    ]

                with patch.object(
                    session.connector, "async_resolve_host", mock_async_resolve
                ):
                    rel_resp = await session.get(
                        f"http://external.example.com:{server.port}/redirect?to=/ok"
                    )
                    assert rel_resp.status == 200
                    rel_resp.close()

                    for evil_loc in (
                        "http://127.0.0.1:8123/",
                        "http://localhost:8123/",
                        "http://sub.localhost./",
                        f"http://rebind.example.com:{server.port}/ok",
                    ):
                        blocked = False
                        try:
                            await session.get(
                                f"http://external.example.com:{server.port}/redirect?to={evil_loc}"
                            )
                        except aiohttp_client.SSRFRedirectError:
                            blocked = True
                        assert blocked, f"Redirect to {evil_loc} was NOT blocked!"
            finally:
                await session.connector.close()
                await aiohttp.ClientSession.close(session)
    finally:
        await server.close()


def test_cve_2026_91129_redirect_ssrf() -> None:
    """4. PoC test: cross-origin loopback redirects blocked, direct/relative allowed."""
    asyncio.run(_run_redirect_ssrf_tests())
    print("[PASS] CVE-2026-91129 PoC: loopback redirect SSRF blocked; relative/local allowed")


def test_cve_2026_91131_and_75515_ssdp() -> None:
    """5. PoC test: async_upnp_client is_valid_location & service URL validation."""
    from async_upnp_client import client_factory
    from async_upnp_client.ssdp_listener import is_valid_location

    blocked_urls = [
        "http://localhost:8123/",
        "http://sub.localhost/",
        "http://localhost./",
        "http://127.0.0.1/",
        "http://[::1]/",
        "http://2130706433/",
        "http://169.254.169.254/latest/meta-data/",
        "http://0.0.0.0/",
    ]
    for url in blocked_urls:
        assert not is_valid_location(url), f"is_valid_location should reject {url}"

    allowed_urls = [
        "http://192.168.1.50:49152/desc.xml",
        "http://[fe80::1]:49152/desc.xml",
    ]
    for url in allowed_urls:
        assert is_valid_location(url), f"is_valid_location should allow {url}"

    assert hasattr(client_factory, "_ipv6_hosts_match"), (
        "Expected async_upnp_client >= 0.48.1 service URL validation"
    )
    print("[PASS] CVE-2026-91131 & CVE-2026-75515 PoC: SSDP location & UPnP validation OK")


def test_alpine_tls_and_pip() -> None:
    """6. Verify OpenSSL, CA bundle loading, aiohttp version, and pip check."""
    import aiohttp

    ver = tuple(int(x) for x in aiohttp.__version__.split(".")[:3])
    assert ver >= (3, 14, 4), f"Expected aiohttp >= 3.14.4, got {aiohttp.__version__}"

    ctx = ssl.create_default_context()
    assert len(ctx.get_ca_certs()) > 0, "No CA certificates loaded"

    res = subprocess.run(
        [sys.executable, "-m", "pip", "check"],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode != 0:
        lines = [ln.strip() for ln in res.stdout.splitlines() if ln.strip()]
        unexpected = [
            ln
            for ln in lines
            if not (
                ln.startswith("homeassistant ")
                and (
                    "aiohttp==3.13.2" in ln
                    or "yarl==1.22.0" in ln
                    or "PyJWT==2.10.1" in ln
                    or "cryptography==46.0.2" in ln
                    or "Pillow==12.0.0" in ln
                )
            )
        ]
        assert not unexpected, f"pip check failed:\n{res.stdout}\n{res.stderr}"
    print(
        f"[PASS] Alpine TLS ({ssl.OPENSSL_VERSION}), aiohttp {aiohttp.__version__}, & pip check OK"
    )


def test_webostv_fix() -> None:
    """7. Verify aiowebostv >= 2.0.3 and backported webostv integration."""
    import importlib
    import importlib.metadata as m

    ver = tuple(int(x) for x in m.version("aiowebostv").split(".")[:3])
    assert ver >= (2, 0, 3), f"Expected aiowebostv >= 2.0.3, got {m.version('aiowebostv')}"

    for mod_name in (
        "homeassistant.components.webostv",
        "homeassistant.components.webostv.config_flow",
        "homeassistant.components.webostv.media_player",
        "homeassistant.components.webostv.notify",
        "homeassistant.components.webostv.triggers.turn_on",
    ):
        importlib.import_module(mod_name)

    print(
        f"[PASS] LG webOS TV 2026.12.3 backport & aiowebostv {m.version('aiowebostv')} OK"
    )


def test_core_deps_versions() -> None:
    """8. Verify pure-Python Core/transport dependency security bumps."""
    import importlib.metadata as m

    def _ver(pkg: str) -> tuple[int, ...]:
        return tuple(int(x) for x in m.version(pkg).split(".")[:3])

    assert _ver("urllib3") >= (2, 8, 0), f"urllib3={m.version('urllib3')}"
    assert _ver("anyio") >= (4, 14, 2), f"anyio={m.version('anyio')}"
    assert _ver("werkzeug") >= (3, 1, 9), f"werkzeug={m.version('werkzeug')}"
    assert _ver("authlib") >= (1, 9, 1), f"authlib={m.version('authlib')}"
    assert _ver("PyJWT") >= (2, 15, 1), f"PyJWT={m.version('PyJWT')}"
    assert _ver("certifi") >= (2026, 11, 20), f"certifi={m.version('certifi')}"
    assert _ver("Brotli") >= (1, 2, 1), f"Brotli={m.version('Brotli')}"
    assert _ver("pillow") >= (13, 0, 0), f"pillow={m.version('pillow')}"
    assert _ver("cryptography") >= (46, 0, 7), f"cryptography={m.version('cryptography')}"
    from PIL import Image
    import brotli
    from cryptography.fernet import Fernet
    assert Image.__name__ and hasattr(brotli, "decompress") and Fernet.generate_key()
    print(
        "[PASS] Core & native deps OK: "
        f"urllib3={m.version('urllib3')}, anyio={m.version('anyio')}, "
        f"werkzeug={m.version('werkzeug')}, authlib={m.version('authlib')}, "
        f"PyJWT={m.version('PyJWT')}, certifi={m.version('certifi')}, "
        f"Brotli={m.version('Brotli')}, pillow={m.version('pillow')}, "
        f"cryptography={m.version('cryptography')}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Verify ha-2025-11-lts patches.")
    parser.add_argument(
        "--allow-non-armv7",
        action="store_true",
        help="Deprecated no-op flag (meteorjson is now verified on all architectures).",
    )
    parser.parse_args()

    print("== ha-2025-11-lts Verification Suite ==")
    test_orjson_meteorjson()
    test_cve_2026_64824_backup_restore()
    test_cve_2026_64825_backup_upload()
    test_cve_2026_91129_redirect_ssrf()
    test_cve_2026_91131_and_75515_ssdp()
    test_alpine_tls_and_pip()
    test_webostv_fix()
    test_core_deps_versions()
    print("== ALL VERIFICATION CHECKS PASSED ==")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
