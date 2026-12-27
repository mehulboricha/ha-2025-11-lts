# Security Policy

## Supported Scope

`ha-2025-11-lts` targets **`ghcr.io/home-assistant/home-assistant:2025.11.3`** (`linux/arm/v7` and `linux/amd64`) through the **May 2027** Alpine 3.22 / `meteorjson` support window.

## Reporting a Vulnerability

If you discover a security issue in `ha-2025-11-lts` itself (such as a patch bypass, checksum issue, or unsafe script behavior), please **do not** open a public GitHub issue.

Instead, report it privately via **GitHub Security Advisories** (`Security` -> `Advisories` -> `Report a vulnerability` on this repository).

## Out-of-Scope Issues

- Minified frontend XSS (`CVE-2026-91130`, `CVE-2026-33044`, `CVE-2026-33045`)
- Home Assistant Companion App vulnerabilities (keep mobile apps updated from official stores)
- Nabu Casa server-side version checks

Always run Home Assistant `2025.11.3` behind network isolation (LAN, Tailscale, WireGuard, or Cloudflare Access / mTLS) rather than exposing it directly to the public internet.
