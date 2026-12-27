# syntax=docker/dockerfile:1

FROM ghcr.io/home-assistant/home-assistant:2025.11.3

ARG HA_LTS_UPGRADE_AIOHTTP=1

ENV HA_LTS_FAIL_OPEN=0 \
    HA_LTS_CACHE_DIR=/tmp/ha-lts-build-cache \
    HA_LTS_UPGRADE_AIOHTTP=${HA_LTS_UPGRADE_AIOHTTP}

COPY apply-patches.sh /opt/ha-lts/apply-patches.sh
COPY patches /opt/ha-lts/patches

RUN chmod +x /opt/ha-lts/apply-patches.sh /opt/ha-lts/patches/*.sh /opt/ha-lts/patches/*.py \
    && sh /opt/ha-lts/apply-patches.sh \
    && rm -rf /tmp/ha-lts-build-cache /var/cache/apk/* /root/.cache/pip /root/.cache/uv \
    && find /usr/src/homeassistant -name '*.ha-lts.bak' -delete
