# syntax=docker/dockerfile:1

FROM ghcr.io/mehulboricha/ha-2025-11-base:latest AS builder

ARG BROTLI_VER="1.2.1"
ARG PILLOW_VER="13.0.0"
ARG CRYPTO_VER="46.0.7"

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
        "Brotli==${BROTLI_VER}" \
        "pillow==${PILLOW_VER}" \
        "cryptography==${CRYPTO_VER}"

FROM scratch AS export
COPY --from=builder /wheels/*.whl /
