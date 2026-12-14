# syntax=docker/dockerfile:1.29

ARG PYTHON_VERSION=3.13
ARG SERVICE_VERSION=0.0.0+dev

FROM ghcr.io/astral-sh/uv:0.13.13 AS uv

FROM node:24-bookworm-slim AS player-build

ARG SERVICE_VERSION
ENV VITE_SERVICE_VERSION=${SERVICE_VERSION}

WORKDIR /build/sendspin_player

COPY sendspin_player/package.json sendspin_player/package-lock.json ./
RUN npm ci

COPY sendspin_player/ ./
RUN npm run build

FROM python:${PYTHON_VERSION}-slim-bookworm

ARG SERVICE_VERSION

LABEL org.opencontainers.image.title="Sendspin Service"
LABEL org.opencontainers.image.description="Standalone Sendspin playback service with HTTP ingest API"
LABEL org.opencontainers.image.source="https://github.com/dutchdronesquad/rh-race-voice"
LABEL org.opencontainers.image.licenses="MIT"

ENV PYTHONUNBUFFERED=1
ENV PYTHONDONTWRITEBYTECODE=1
ENV SENDSPIN_SERVICE_VERSION=${SERVICE_VERSION}
ENV SENDSPIN_INGEST_HOST=0.0.0.0
ENV SENDSPIN_INGEST_PORT=8766
ENV SENDSPIN_HOST=0.0.0.0
ENV SENDSPIN_PORT=8927
ENV SENDSPIN_ADVERTISE=false
ENV SENDSPIN_MAX_BODY_MB=50
ENV SENDSPIN_PLAYER_DIR=/opt/sendspin-service/player
ENV SENDSPIN_STATE_DIR=/var/lib/sendspin-service

WORKDIR /opt/sendspin-service

COPY pyproject.toml uv.lock ./
COPY packaging/orjson-excludes.txt /tmp/orjson-excludes.txt

RUN python3 - <<'PY' > /tmp/sendspin-service-requirements.txt
import tomllib
from pathlib import Path
for dep in tomllib.loads(Path("pyproject.toml").read_text())["project"]["optional-dependencies"]["sendspin-service"]:
    print(dep)
PY

RUN apt-get update && apt-get install --no-install-recommends -y libstdc++6 \
    && rm -rf /var/lib/apt/lists/*

RUN --mount=from=uv,source=/uv,target=/usr/local/bin/uv \
    --mount=type=cache,target=/root/.cache/uv \
    uv pip install --system --excludes /tmp/orjson-excludes.txt --requirements /tmp/sendspin-service-requirements.txt \
    && rm /tmp/sendspin-service-requirements.txt /tmp/orjson-excludes.txt

COPY sendspin_service ./sendspin_service
COPY custom_plugins ./custom_plugins
COPY custom_plugins/race_voice/assets/*.wav ./sendspin_service/assets/
COPY --from=player-build /build/custom_plugins/race_voice/player ./player

RUN useradd --no-create-home --uid 10001 --shell /usr/sbin/nologin sendspin
RUN mkdir -p /var/lib/sendspin-service && chown sendspin:sendspin /var/lib/sendspin-service

USER sendspin

EXPOSE 8766 8927

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8766/health', timeout=3).read()"

CMD ["python", "-m", "sendspin_service", "serve"]
