"""Help desk ticket API: a small service used to practice Docker and CI/CD.

Endpoints
  GET   /health          liveness + database check (used by Docker and CI)
  GET   /tickets         list tickets, optional ?status=open
  POST  /tickets         create a ticket {title, requester, priority}
  PATCH /tickets/<id>    update status {status}
  GET   /metrics         ticket counts by status, Prometheus text format
"""
import os
from datetime import datetime, timezone

from flask import Flask, jsonify, request
from sqlalchemy import (Column, DateTime, Integer, MetaData, String, Table,
                        create_engine, func, select, text)

PRIORITIES = {"low", "medium", "high", "critical"}
STATUSES = {"open", "in_progress", "resolved", "closed"}

metadata = MetaData()
tickets = Table(
    "tickets", metadata,
    Column("id", Integer, primary_key=True),
    Column("title", String(200), nullable=False),
    Column("requester", String(120), nullable=False),
    Column("priority", String(20), nullable=False),
    Column("status", String(20), nullable=False, default="open"),
    Column("created_at", DateTime(timezone=True), nullable=False),
)


def row_to_dict(r):
    d = dict(r._mapping)
    d["created_at"] = d["created_at"].isoformat()
    return d


def create_app(database_url=None):
    app = Flask(__name__)
    url = database_url or os.environ.get("DATABASE_URL", "sqlite:///tickets.db")
    engine = create_engine(url, pool_pre_ping=True)
    metadata.create_all(engine)
    app.config["ENGINE"] = engine

    @app.get("/health")
    def health():
        try:
            with engine.connect() as c:
                c.execute(text("SELECT 1"))
            return jsonify(status="ok", database="ok", version=os.environ.get("APP_VERSION", "dev"))
        except Exception:
            return jsonify(status="degraded", database="unreachable"), 503

    @app.get("/tickets")
    def list_tickets():
        q = select(tickets).order_by(tickets.c.id)
        status = request.args.get("status")
        if status:
            if status not in STATUSES:
                return jsonify(error=f"status must be one of {sorted(STATUSES)}"), 400
            q = q.where(tickets.c.status == status)
        with engine.connect() as c:
            return jsonify([row_to_dict(r) for r in c.execute(q)])

    @app.post("/tickets")
    def create_ticket():
        body = request.get_json(silent=True) or {}
        title = (body.get("title") or "").strip()
        requester = (body.get("requester") or "").strip()
        priority = (body.get("priority") or "medium").lower()
        if not title or not requester:
            return jsonify(error="title and requester are required"), 400
        if priority not in PRIORITIES:
            return jsonify(error=f"priority must be one of {sorted(PRIORITIES)}"), 400
        with engine.begin() as c:
            new_id = c.execute(tickets.insert().values(
                title=title[:200], requester=requester[:120], priority=priority,
                status="open", created_at=datetime.now(timezone.utc))).inserted_primary_key[0]
            row = c.execute(select(tickets).where(tickets.c.id == new_id)).one()
        return jsonify(row_to_dict(row)), 201

    @app.patch("/tickets/<int:ticket_id>")
    def update_ticket(ticket_id):
        status = ((request.get_json(silent=True) or {}).get("status") or "").lower()
        if status not in STATUSES:
            return jsonify(error=f"status must be one of {sorted(STATUSES)}"), 400
        with engine.begin() as c:
            res = c.execute(tickets.update().where(tickets.c.id == ticket_id).values(status=status))
            if res.rowcount == 0:
                return jsonify(error="ticket not found"), 404
            row = c.execute(select(tickets).where(tickets.c.id == ticket_id)).one()
        return jsonify(row_to_dict(row))

    @app.get("/metrics")
    def metrics():
        with engine.connect() as c:
            counts = dict(c.execute(select(tickets.c.status, func.count()).group_by(tickets.c.status)).all())
        lines = ["# HELP helpdesk_tickets Tickets by status", "# TYPE helpdesk_tickets gauge"]
        lines += [f'helpdesk_tickets{{status="{s}"}} {counts.get(s, 0)}' for s in sorted(STATUSES)]
        return "\n".join(lines) + "\n", 200, {"Content-Type": "text/plain; version=0.0.4"}

    return app

