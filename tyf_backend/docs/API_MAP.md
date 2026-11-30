# API Map (`API_MAP.md`)

Living endpoint reference for `tyf_backend/` (mounted under `/v1`).

| Method & Path | Module | Purpose |
| :--- | :--- | :--- |
| `GET /v1/health` | `endpoints/v1/health/router.py` | Service & DB health check |
| `/v1/auth/*` | `endpoints/v1/auth/user.py` | Authentication & user routes |
