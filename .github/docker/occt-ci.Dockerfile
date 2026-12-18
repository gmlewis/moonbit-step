# Prebuilt CI image with Open CASCADE (occt-draw / DRAWEXE), Python OCP
# (cadquery-ocp), and native build tools for gmlewis/moonbit-step and
# gmlewis/moonbit-cad GitHub Actions workflows.
#
# Published as ghcr.io/gmlewis/moonbit-step/occt-ci:ubuntu-24.04 by
# .github/workflows/occt-ci-image.yml.
FROM ubuntu:24.04

ARG DEBIAN_FRONTEND=noninteractive
ARG CADQUERY_OCP_VERSION=8.0.1.1.0

RUN apt-get update && apt-get install -y --no-install-recommends \
      bash \
      build-essential \
      ca-certificates \
      curl \
      findutils \
      git \
      gzip \
      libgl1 \
      libglu1-mesa \
      libocct-draw-dev \
      libx11-6 \
      libxi6 \
      libxmu6 \
      libxrender1 \
      occt-draw \
      python3 \
      python3-pip \
      tar \
      unzip \
      zstd \
    && rm -rf /var/lib/apt/lists/*

RUN python3 -m pip install --no-cache-dir --break-system-packages \
      "cadquery-ocp==${CADQUERY_OCP_VERSION}"

# Verify both OCCT DRAWEXE and Python OCP work before publishing the image.
RUN (command -v occt-draw || command -v DRAWEXE) \
    && python3 -c "import OCP; print('OCP ok')"
