# Backend Guide (`BACKEND_GUIDE.md`)

Guide for `tyf_backend/` (FastAPI + SQLAlchemy + Pydantic + Pytest).

## 1. Layer Flow
`endpoints/v1/<feature>/` (FastAPI Router) ➔ `schemas/` (Pydantic) ➔ `models/` (SQLAlchemy ORM) ➔ `db/session.py`

## 2. Rules
- Prefix all API routes under `/v1` (`settings.API_V1_STR`) via `endpoints/v1/router.py`.
- Keep environment configuration in `config/settings.py` (`.env` is never committed).
- Run `pytest` in `tyf_backend/` after any backend change.
