# syntax=docker/dockerfile:1

FROM ghcr.io/mehulboricha/ha-2025-11-base:latest AS native-builder

RUN apk add --no-cache \
        build-base \
        cargo \
        freetype-dev \
        lcms2-dev \
        libffi-dev \
        libjpeg-turbo-dev \
        libwebp-dev \
        openjpeg-dev \
        openssl-dev \
        python3-dev \
        rust \
        tiff-dev \
        zlib-dev \
    && pip wheel --no-cache-dir --no-deps --wheel-dir /wheels \
        "Brotli==1.2.1" \
        "pillow==13.0.0" \
        "cryptography==46.0.7"

FROM ghcr.io/mehulboricha/ha-2025-11-base:latest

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
COPY --from=native-builder /wheels /opt/ha-lts/native-wheels

RUN chmod +x /opt/ha-lts/apply-patches.sh /opt/ha-lts/patches/*.sh /opt/ha-lts/patches/*.py /opt/ha-lts/verify.py \
    && apk add --no-cache freetype lcms2 libjpeg-turbo libwebp openjpeg tiff \
    && sh /opt/ha-lts/apply-patches.sh \
    && rm -rf /opt/ha-lts/native-wheels /tmp/ha-lts-build-cache /var/cache/apk/* /root/.cache/pip /root/.cache/uv \
    && find /usr/src/homeassistant -name '*.ha-lts.bak' -delete
