# Only used by the reviewed GHCR-only workflow, not by Telegram upstream/VDS.
FROM ghcr.io/astral-sh/uv@sha256:9e1c389e8f3a953f5ae331d9ff0bc33740f897ac790c7333a3dc2326606b16fe AS uv
FROM docker.io/library/python@sha256:e123d49d13f666b842ae2b925bf30703910481c67c89edc0a6b42e09d2b2168d

# Debian snapshot signed metadata is still verified. The historical snapshot's
# moving Valid-Until value is not a suitable freshness gate for a pinned input.
RUN rm -f /etc/apt/sources.list.d/debian.sources && \
    printf '%s\n' \
      'deb [check-valid-until=no] https://snapshot.debian.org/archive/debian/20261207T000000Z/ trixie main' \
      'deb [check-valid-until=no] https://snapshot.debian.org/archive/debian-security/20261207T000000Z/ trixie-security main' \
      > /etc/apt/sources.list && \
    apt-get update -o Acquire::Retries=2 && \
    apt-get install -y --no-install-recommends curl ca-certificates && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY pyproject.toml uv.lock build-constraints.txt ./
RUN mkdir -p src && touch src/__init__.py
COPY src/_version.py ./src/_version.py
COPY --from=uv /uv /bin/uv
ENV UV_BUILD_CONSTRAINT=/app/build-constraints.txt UV_NO_PROGRESS=1
RUN uv sync --frozen --no-dev --no-install-project --no-cache
ENV VIRTUAL_ENV=/app/.venv
ENV PATH="/app/.venv/bin:$PATH"

RUN groupadd -g 1000 appuser && useradd -u 1000 -g appuser -m -s /bin/sh appuser && \
    mkdir -p logs && chown -R appuser:appuser /app
COPY --chown=appuser:appuser src/ ./src/
USER appuser
ENV SERVER_MODE=http-auth HOST=0.0.0.0 PORT=8000 PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=2 \
  CMD ["curl", "-fsS", "http://127.0.0.1:8000/health"]
CMD ["python", "-m", "src.server"]
