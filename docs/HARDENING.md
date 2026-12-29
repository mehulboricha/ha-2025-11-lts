# Defense-in-Depth Hardening Guide

`ha-2025-11-lts` patches OS packages, `orjson`, Python Core CVEs, `async-upnp-client`, `aiohttp`, and `webostv`, **but cannot patch minified frontend JavaScript (`CVE-2026-91130`, `CVE-2026-33044`, `CVE-2026-33045`)**. Treat network isolation and authentication at the edge as your primary defense.

---

## 1. Never Expose Home Assistant Directly to the Internet

Do **not** port-forward port `8123` on your router. Use one of:

- **Tailscale / WireGuard (Recommended):** Keep Home Assistant strictly on your LAN + private mesh VPN. Zero public attack surface.
- **Cloudflare Tunnel + mTLS / Cloudflare Access:** If you need external access without a VPN client, put Home Assistant behind a Cloudflare Tunnel with **mTLS client certificates** (natively supported by the iOS/Android Home Assistant Companion App) or **Cloudflare Access** SSO so unauthenticated requests never reach Home Assistant.

### Cloudflare Tunnel WAF & Rate-Limiting (When Cloudflare Access / mTLS Cannot Be Used)

If you must expose Home Assistant through a Cloudflare Tunnel without Access or mTLS (for example, for webhooks or smart-assistant integrations), configure these **Cloudflare Dashboard** rules on your zone (free plan supports 1 rate-limiting rule + 5 custom WAF rules):

1. **Rate-Limit Authentication Endpoints (Free Plan — Security → WAF → Rate limiting rules):**
   - **Rule name:** `HA Auth Rate Limit`
   - **When incoming requests match:**
     ```text
     (http.host eq "ha.yourdomain.com" and starts_with(http.request.uri.path, "/auth/"))
     ```
   - **Characteristics:** `IP`
   - **Requests:** `10` requests in `10 seconds` (or `1 minute` if available) → **Action:** `Block` for `1 minute` (or `10 seconds` on Free plan).

2. **Block Unneeded Admin/Backup Paths Externally (Security → WAF → Custom rules):**
   - **Rule name:** `Block HA Backup & Hassio APIs Externally`
   - **When incoming requests match:**
     ```text
     (http.host eq "ha.yourdomain.com" and (starts_with(http.request.uri.path, "/api/backup") or starts_with(http.request.uri.path, "/api/hassio")))
     ```
   - **Action:** `Block` (manage backups on LAN only).

3. **Block Known Bad Methods / Scanners (Security → WAF → Custom rules):**
   - **Rule name:** `HA Bot / Scanner Filter`
   - **When incoming requests match:**
     ```text
     (http.host eq "ha.yourdomain.com" and (http.request.uri.path contains ".php" or http.request.uri.path contains ".env" or http.request.uri.path contains "wp-admin"))
     ```
   - **Action:** `Block`

4. **Enable Bot Fight Mode & TLS 1.2+:**
   - **Security → Bots:** Turn on **Bot Fight Mode**.
   - **SSL/TLS → Edge Certificates:** Set **Minimum TLS Version** to `TLS 1.2`, enable **Always Use HTTPS**.

5. **On Home Assistant (`configuration.yaml`):**
   - Enable **MFA (TOTP)** on every user account.
   - Set `ip_ban_enabled: true`, `login_attempts_threshold: 5`, and `use_x_forwarded_for: true` with `trusted_proxies` set to your `cloudflared` container/host IP (not `0.0.0.0/0`) so HA bans the real client IP, not `cloudflared`.

---

## 2. Home Assistant `configuration.yaml` Hardening

Enable automatic IP banning for brute-force login attempts and restrict `trusted_proxies` to your actual reverse proxy IP (if using one):

```yaml
http:
  ip_ban_enabled: true
  login_attempts_threshold: 5
  # Only enable these if sitting behind a local reverse proxy / Cloudflare Tunnel:
  # use_x_forwarded_for: true
  # trusted_proxies:
  #   - 127.0.0.1
  #   - 172.16.0.0/12
```

---

## 3. Reverse Proxy Security Headers (Optional — Caddy / Nginx)

If you front Home Assistant with Caddy or Nginx on your LAN, add defensive response headers:

### Caddy
```caddyfile
ha.local {
    reverse_proxy 127.0.0.1:8123
    header {
        X-Content-Type-Options "nosniff"
        Referrer-Policy "strict-origin-when-cross-origin"
        X-Frame-Options "SAMEORIGIN"
    }
}
```

### Nginx
```nginx
location / {
    proxy_pass http://127.0.0.1:8123;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;

    add_header X-Content-Type-Options "nosniff" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;
    add_header X-Frame-Options "SAMEORIGIN" always;
}
```

---

## 4. Keep Companion Apps Updated

- **Mobile Apps:** Keep the iOS and Android Home Assistant Companion Apps updated from the App Store / Play Store.
- **Single `:latest` Image:** GHCR retains only the latest verified `:latest` build (`ghcr.io/mehulboricha/ha-2025-11-lts:latest`).
