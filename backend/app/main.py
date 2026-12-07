"""FinMate FastAPI backend. Run: uvicorn app.main:app --reload"""
from contextlib import asynccontextmanager
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import inspect, text
from apscheduler.schedulers.background import BackgroundScheduler
from app.core.config import settings
from app.core.deps import Base, engine
from app.models import models  # noqa: F401  (register tables)
from app.api.routers.ai import router as ai_router
from app.api.routers.auth import router as auth_router
from app.api.routers.finance import router as finance_router
from app.api.routers.insight import router as insight_router
from app.api.routers.payment import router as payment_router

scheduler = BackgroundScheduler()


def _migrate_budget_columns():
    """Add savings-budget columns to databases created by older versions."""
    inspector = inspect(engine)
    if "budgets" not in inspector.get_table_names():
        return
    existing = {c["name"] for c in inspector.get_columns("budgets")}
    statements = []
    if "budget_type" not in existing:
        statements.append(
            "ALTER TABLE budgets ADD COLUMN budget_type TEXT NOT NULL "
            "DEFAULT 'expense'")
    if "title" not in existing:
        statements.append("ALTER TABLE budgets ADD COLUMN title TEXT")
    if "saved_amount" not in existing:
        statements.append(
            "ALTER TABLE budgets ADD COLUMN saved_amount NUMERIC(14,2) "
            "NOT NULL DEFAULT 0")
    if statements:
        with engine.begin() as conn:
            for stmt in statements:
                conn.execute(text(stmt))


def _migrate_amount_precision():
    """Widen amount columns to numeric(20,2) for triliunan-scale values.

    SQLite stores numbers dynamically so only PostgreSQL needs the ALTER.
    """
    if engine.dialect.name != "postgresql":
        return
    inspector = inspect(engine)
    tables = set(inspector.get_table_names())
    targets = (
        ("transactions", "amount"),
        ("budgets", "amount"),
        ("budgets", "saved_amount"),
    )
    with engine.begin() as conn:
        for table, column in targets:
            if table not in tables:
                continue
            col = next((c for c in inspector.get_columns(table)
                        if c["name"] == column), None)
            if col is None:
                continue
            precision = getattr(col["type"], "precision", None)
            if precision is not None and precision >= 20:
                continue
            conn.execute(text(
                f"ALTER TABLE {table} ALTER COLUMN {column} "
                "TYPE NUMERIC(20,2)"))


def _cron_import():
    # Cron: every 15 min import Gmail for all connected users.
    from app.core.deps import SessionLocal
    from app.models.models import OAuthToken
    from app.services.gmail_service import import_unread
    db = SessionLocal()
    try:
        for row in db.query(OAuthToken).all():
            try:
                import_unread(db, row.user_id)
            except Exception:
                pass
    finally:
        db.close()

@asynccontextmanager
async def lifespan(app: FastAPI):
    Base.metadata.create_all(bind=engine)
    _migrate_budget_columns()
    _migrate_amount_precision()
    scheduler.add_job(_cron_import, "interval", minutes=15, id="gmail_import")
    scheduler.start()
    yield
    scheduler.shutdown()

app = FastAPI(title="FinMate API", version="1.0.0", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=[settings.CORS_ORIGINS] if settings.CORS_ORIGINS != "*" else ["*"],
                   allow_credentials=True, allow_methods=["*"], allow_headers=["*"])

# Auth + user (paths embed /auth and /user per spec)
app.include_router(auth_router, tags=["auth"])
# Finance: transactions/categories
app.include_router(finance_router, tags=["finance"])
# Dashboard/budgets/AI/insights/gmail
app.include_router(insight_router, tags=["insights"])
# Voice input parsing
app.include_router(ai_router, tags=["ai"])
# Midtrans Snap checkout + webhook
app.include_router(payment_router)

@app.get("/health")
def health():
    return {"status": "ok"}
