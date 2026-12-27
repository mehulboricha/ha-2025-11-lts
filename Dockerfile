# syntax=docker/dockerfile:1

FROM ghcr.io/home-assistant/home-assistant:2025.11.3

LABEL org.opencontainers.image.title="HA 2025.11 LTS" \
      org.opencontainers.image.description="HA 2025.11 LTS — Unified security, OS hardening, and integration compatibility image for Home Assistant 2025.11.3 (armv7l/amd64)" \
      org.opencontainers.image.source="https://github.com/mehulboricha/ha-2025-11-lts" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="latest"

ARG HA_LTS_UPGRADE_AIOHTTP=1

ENV HA_LTS_FAIL_OPEN=0 \
    HA_LTS_CACHE_DIR=/tmp/ha-lts-build-cache \
    HA_LTS_UPGRADE_AIOHTTP=${HA_LTS_UPGRADE_AIOHTTP}

COPY apply-patches.sh /opt/ha-lts/apply-patches.sh
COPY patches /opt/ha-lts/patches
COPY tests/verify.py /opt/ha-lts/verify.py

RUN chmod +x /opt/ha-lts/apply-patches.sh /opt/ha-lts/patches/*.sh /opt/ha-lts/patches/*.py /opt/ha-lts/verify.py \
    && sh /opt/ha-lts/apply-patches.sh \
    && rm -rf /tmp/ha-lts-build-cache /var/cache/apk/* /root/.cache/pip /root/.cache/uv \
    && find /usr/src/homeassistant -name '*.ha-lts.bak' -delete
