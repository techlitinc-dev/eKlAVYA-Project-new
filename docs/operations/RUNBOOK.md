# eKLAVYA Operations Runbook (Phase 10)

**Applies to:** FastAPI backend (`Backend/`), React SPA (`Frontend_Website/`), Android release (`Android_App/`).
**Current baseline:** `GAP.md` + `artifacts/qa/release_gate_summary.json`.

## 1. Production topology

- `frontend` (`Frontend_Website/Dockerfile`): non-root Nginx (`nginxinc/nginx-unprivileged:1.27-alpine`, port `8080`). Serves the Vite SPA with direct-route fallback (`try_files $uri $uri/ /index.html`), immutable `/assets/` caching, security headers/CSP, and reverse-proxies `/api`, `/health`, and `/ready` to `backend:8000` with buffering disabled for SSE.
- `backend` (`Backend/Dockerfile`): non-root `python:3.12-slim`, multi-worker `uvicorn` (`WEB_WORKERS`, default 2) with `--proxy-headers` and duplicate access logs disabled.
- `firestore.rules` / `firestore.indexes.json`: deployed via Firebase CLI (`firebase deploy --only firestore:rules,firestore:indexes`). All client SDK access is denied; clients use FastAPI REST and the Firebase Admin SDK enforces ownership.
- Local/VM orchestration: `docker-compose.yml` (healthchecks, CPU/memory limits, `no-new-privileges`, read-only frontend root). Docker is not installed on the audit workstation; image builds must be verified in CI/staging.

## 2. Required production environment

`Backend/core/config.py::validate_environment_settings` fails startup in `ENVIRONMENT=production` unless all of these are set:

| Variable | Requirement in production |
|---|---|
| `TESTING_MODE` | `false` |
| `REPOSITORY_BACKEND` | `firestore` (memory is rejected) |
| `SEED_ON_STARTUP` / `DEMO_SEEDING` / `MOCK_PROVIDERS` | all `false` |
| `JWT_SECRET` (or `JWT_SECRET_KEY`) | >= 32 chars, not a known placeholder |
| `SUPERADMIN_PASSWORD_HASH` | dedicated bcrypt (`$2...`), not the dev hash |
| `FIREBASE_CREDENTIALS_PATH` | readable service-account file |
| `CORS_ALLOWED_ORIGINS` (or `CORS_ORIGINS`) | comma-separated explicit `https://` origins (no `*` or localhost) |
| `GOOGLE_API_KEY` / `GEMINI_MODEL` | non-placeholder key and model |
| `RAZORPAY_KEY_ID` / `RAZORPAY_KEY_SECRET` | `rzp_live_...` + secret (staging may use `rzp_test_...`) |

Optional: `LOG_FORMAT=json` (automatic in production), `RELEASE_VERSION` / `GIT_SHA`, `METRICS_BEARER_TOKEN`, `GEMINI_REQUEST_TIMEOUT` (default `30`), `WEB_WORKERS`.

Frontend build: `VITE_API_BASE_URL` (empty = same-origin behind Nginx; otherwise the explicit `https://` API origin). Android release: `--dart-define=EKLAVYA_BASE_URL=https://...` and `--dart-define=RAZORPAY_KEY_ID=rzp_live_...` (validated by `AppConfig.fromEnvironment`), plus release signing via gitignored `Android_App/android/key.properties` or `EKLAVYA_UPLOAD_*` env vars. Without signing credentials, release builds fail fast unless `-PallowDebugSigning=true` is explicitly passed for local smoke builds.

## 3. Probes, metrics, and alerts

| Endpoint | Purpose | Behavior |
|---|---|---|
| `GET /health` | Liveness | Always 200 if the process is up; returns `version`, `environment`, `uptime_seconds`. No external I/O. |
| `GET /ready` | Readiness | Checks config validity + Firestore read with a **2.0s** bound; in production also requires live AI and Razorpay config. Returns **503** with per-check errors and active alerts on failure. |
| `GET /metrics` | Prometheus scrape | Prometheus text format (`eklavya_http_requests_total`, `eklavya_http_request_duration_seconds_*`, `eklavya_payment_failures_total`, `eklavya_ai_requests_total`, `eklavya_dependency_up`, `eklavya_alerts_active`). Requires `Authorization: Bearer $METRICS_BEARER_TOKEN` when set; restrict at ingress to the monitoring network. |

Built-in alert rules (`MetricsRegistry.evaluate_alerts`):

| Code | Severity | Condition | First response |
|---|---|---|---|
| `DEPENDENCY_DOWN` | critical | Any probed dependency (`storage`, `ai_provider`, `payment_provider`) is down | Check `/ready`; verify Firestore/service-account and provider status |
| `READINESS_FAILING` | critical | `/ready` returned 503 | Pull the instance from the load balancer; roll back if post-deploy |
| `HTTP_5XX_RATE_HIGH` | warning | >5% of the last >=20 requests returned 5xx | Correlate `X-Request-Id` in JSON logs; check recent deploy |
| `PAYMENT_FAILURES` | warning | >=3 `/api/payment/*` 4xx/5xx responses since start | Check Razorpay dashboard/webhook delivery and key mode |

External alert routing (PagerDuty/Slack/email) requires a Prometheus Alertmanager webhook in staging/production and is **pending infrastructure approval**.

## 4. Log correlation and redaction

- Every response carries `X-Request-Id` (honoring an inbound `X-Request-Id`). Pass `request_id` when reporting an incident.
- In production, logs are single-line JSON (`timestamp`, `level`, `logger`, `message`, `request_id`, `method`, `route`, `status`, `duration_ms`).
- `RedactingFilter` strips `Authorization`/Bearer tokens, JWTs, bcrypt hashes, passwords, OTPs, API keys, and secrets. Query strings and request bodies are never logged by `ObservabilityMiddleware`.

## 5. Deploy and rollback

1. Merge only after `./scripts/verify_release.sh` passes (7/7 steps; see `.github/workflows/release-gate.yml`).
2. Deploy to staging: `./scripts/deploy_staging.sh --target staging --version <git-sha>`.
   - The script records the previous version, rolls out Compose services, and polls `/ready` for up to 60s.
   - If readiness fails, it automatically invokes `scripts/rollback.sh` to the previous healthy tag and exits non-zero.
3. Production rollout requires explicit human sign-off and `ALLOW_PRODUCTION_DEPLOY=I_APPROVE_PRODUCTION`:
   `./scripts/deploy_staging.sh --target production --version <git-sha>`.
4. Manual rollback: `./scripts/rollback.sh --target <env> [--to <git-sha>]`.

## 6. Backup and recovery

- **What is backed up:** all top-level Firestore collections plus `schedules/*/progress` and `subscriptions/*/history` (JSONL), `LOCAL_UPLOAD_DIR`, `LOCAL_MEDIA_DIR`, `Backend/data/` static syllabus/content, and a **redacted** config summary. Every file has a SHA-256 checksum in `manifest.json`.
- **Schedule / targets:** daily scheduled export (cron/Cloud Scheduler) to versioned, encrypted object storage; enable Firestore point-in-time recovery (PITR) for **RPO <= 5 min**; without PITR, scheduled exports give **RPO <= 24h**. Target **RTO <= 30 min**.
- **Create a backup (operator CLI, same env as the server):**
  `python3 scripts/backup_data.py --out /secure/backups`
  - For local fallback snapshots, pass `--snapshot-dir <dir> --allow-memory` explicitly; the CLI refuses to guess a local snapshot otherwise.
- **Verify / restore drill (isolated, never touches live cloud data):**
  `python3 scripts/restore_drill.py --backup /secure/backups/eklavya_backup_<ts> --report artifacts/qa/restore_drill_report.json`
  - Verifies every SHA-256 checksum, restores into a fresh isolated store, reconciles collection counts, checks for orphan `children.parent_id` and `analytics_reports.student_id`, and records RTO.
- **Cloud restore (requires explicit approval):** restore the verified export into an isolated Firebase project first, run smoke + reconciliation checks, then promote via DNS/traffic shift. Never overwrite production documents in place without a reviewed migration plan.
- **Last recorded local drill (2026-12-14):** isolated live server snapshot → backup → wipe → restore drill reconciled **4/4 documents** (`parents`, `children`, `sessions`, `exam_preferences`) in **0.778s** (`artifacts/qa/restore_drill_report.json`). Real cloud Firestore restore remains **pending staging credentials/approval**.

## 7. Incident quick reference

- **AI provider outage / quota exhaustion:** AI endpoints return typed 503/429 without fabricated content. Confirm `GOOGLE_API_KEY` quota/model; keep `MOCK_PROVIDERS=false` in production.
- **Razorpay outage / signature failures:** orders fail with retryable errors (no demo orders). Verify `RAZORPAY_KEY_ID` mode matches environment; inspect `eklavya_payment_failures_total`.
- **Stale SPA chunk after deploy:** `index.html` is served `no-store`; `vite:preloadError` triggers a single throttled reload. Purge CDN cache for `index.html` if a CDN sits in front of Nginx.
