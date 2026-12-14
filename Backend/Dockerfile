# syntax=docker/dockerfile:1
FROM python:3.12-slim AS runtime

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PORT=8000 \
    WEB_WORKERS=2

RUN groupadd --system eklavya && useradd --system --gid eklavya --home-dir /app eklavya

WORKDIR /app

COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

COPY --chown=eklavya:eklavya . .
RUN mkdir -p /app/local_data/uploads /app/local_data/media /app/logs \
    && chown -R eklavya:eklavya /app/local_data /app/logs

USER eklavya

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
    CMD ["python3", "-c", "import os,urllib.request; urllib.request.urlopen('http://127.0.0.1:'+os.getenv('PORT','8000')+'/ready', timeout=3)"]

# ObservabilityMiddleware already emits redacted structured access logs with
# request IDs, so uvicorn's duplicate access log is disabled.
CMD ["sh", "-c", "exec uvicorn main:app --host 0.0.0.0 --port \"${PORT:-8000}\" --workers \"${WEB_WORKERS:-2}\" --proxy-headers --no-access-log"]
