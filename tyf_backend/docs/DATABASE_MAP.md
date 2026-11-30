# Database Map (`DATABASE_MAP.md`)

Database setup for `tyf_backend/`.

- **Engine & Session:** `tyf_backend/db/session.py` (`DB_CONNECTION` from `config/settings.py`).
- **Declarative Base & Init:** `tyf_backend/db/base.py`, `tyf_backend/db/init_db.py`.
- **ORM Models:** `tyf_backend/models/__init__.py`.

*(Note: `tyf_mobile/` uses its own local SQLite schema in `tyf_mobile/lib/database/tables/` and Cloud Firestore subcollections.)*
