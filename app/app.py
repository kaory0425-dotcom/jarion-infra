"""자리온(JariOn) 예약 API.

엔드포인트
  GET  /                         안내 페이지
  GET  /api/events               행사 목록 (Redis 캐시)
  GET  /api/events/<id>          행사 한 건과 남은 좌석 (Redis 캐시)
  POST /api/events/<id>/reserve  예약. 본문 {"user_id": "u000001"}
  GET  /healthz                  프로세스 생존 확인 (DB를 보지 않는다)
  GET  /readyz                   DB 연결 확인
  GET  /metrics                  Prometheus 지표

설정은 환경변수로 받는다 (/etc/jarion/app.env).
"""
import json
import os
import re
import time
from contextlib import contextmanager
from functools import wraps

import psycopg2
import psycopg2.pool
import redis
from flask import Flask, Response, g, jsonify, request
from prometheus_client import (
    CONTENT_TYPE_LATEST,
    CollectorRegistry,
    Counter,
    Histogram,
    generate_latest,
    multiprocess,
)

NODE_NAME = os.environ.get("NODE_NAME", "local")
DB_DSN = os.environ.get("DB_DSN", "host=127.0.0.1 dbname=jarion user=jarion password=jarion")
REDIS_URL = os.environ.get("REDIS_URL", "redis://127.0.0.1:6379/0")
CACHE_ENABLED = os.environ.get("CACHE_ENABLED", "true").lower() == "true"
CACHE_TTL = int(os.environ.get("CACHE_TTL", "2"))
DB_POOL_MAX = int(os.environ.get("DB_POOL_MAX", "8"))
USER_ID_RE = re.compile(r"^[A-Za-z0-9_-]{1,32}$")

app = Flask(__name__)

REQS = Counter("jarion_http_requests_total", "HTTP 요청 수", ["endpoint", "method", "status"])
LAT = Histogram(
    "jarion_http_request_seconds",
    "HTTP 요청 처리 시간",
    ["endpoint"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.2, 0.3, 0.5, 1, 2, 5),
)
CACHE = Counter("jarion_cache_total", "애플리케이션 캐시 조회 결과", ["result"])
RESV = Counter("jarion_reservations_total", "예약 시도 결과", ["result"])
DB_RETRY = Counter("jarion_db_retries_total", "끊긴 DB 연결 때문에 다시 시도한 횟수")

_pool = None
_redis = None


def pool():
    """프로세스마다 하나씩 만드는 DB 연결 풀."""
    global _pool
    if _pool is None:
        _pool = psycopg2.pool.ThreadedConnectionPool(1, DB_POOL_MAX, dsn=DB_DSN, connect_timeout=2)
    return _pool


@contextmanager
def db():
    """연결을 빌려 주고, 끊어진 연결은 버린다 (DB 페일오버 뒤 재연결을 위해)."""
    conn = pool().getconn()
    broken = False
    try:
        yield conn
        conn.commit()
    except (psycopg2.OperationalError, psycopg2.InterfaceError):
        broken = True
        raise
    except Exception:
        conn.rollback()
        raise
    finally:
        pool().putconn(conn, close=broken)


def retry_db(view):
    """DB 연결이 끊겨 있으면 한 번만 다시 시도한다.

    DB가 재시작되거나 페일오버되면 풀에 남아 있던 연결은 처음 쓸 때 실패한다.
    그 연결은 db()가 버리므로, 다시 시도하면 새 연결로 처리된다.
    예약은 (event_id, user_id) 유일 제약이 있어 다시 시도해도 이중 예약이 되지 않는다.
    """

    @wraps(view)
    def wrapper(*args, **kwargs):
        try:
            return view(*args, **kwargs)
        except (psycopg2.OperationalError, psycopg2.InterfaceError):
            DB_RETRY.inc()
            return view(*args, **kwargs)

    return wrapper


def rds():
    global _redis
    if _redis is None:
        _redis = redis.Redis.from_url(
            REDIS_URL, socket_timeout=0.2, socket_connect_timeout=0.2, decode_responses=True
        )
    return _redis


def cache_get(key):
    """캐시 조회. Redis가 죽어 있으면 조용히 DB로 넘어간다."""
    if not CACHE_ENABLED:
        CACHE.labels("disabled").inc()
        return None
    try:
        val = rds().get(key)
    except redis.RedisError:
        CACHE.labels("error").inc()
        return None
    CACHE.labels("hit" if val is not None else "miss").inc()
    return val


def cache_set(key, value):
    if not CACHE_ENABLED:
        return
    try:
        rds().setex(key, CACHE_TTL, value)
    except redis.RedisError:
        pass


def cache_del(*keys):
    if not CACHE_ENABLED:
        return
    try:
        rds().delete(*keys)
    except redis.RedisError:
        pass


@app.before_request
def _start():
    g.t0 = time.perf_counter()


@app.after_request
def _record(resp):
    ep = request.url_rule.rule if request.url_rule else "unmatched"
    if ep != "/metrics":
        LAT.labels(ep).observe(time.perf_counter() - g.t0)
        REQS.labels(ep, request.method, str(resp.status_code)).inc()
    resp.headers["X-Served-By"] = NODE_NAME
    return resp


@app.errorhandler(psycopg2.Error)
def _db_error(_exc):
    return jsonify(error="database_unavailable"), 503


@app.get("/")
def index():
    html = (
        "<!doctype html><meta charset='utf-8'><title>자리온</title>"
        "<h1>자리온 JariOn</h1><p>교내 행사 선착순 예약</p>"
        f"<p>응답 서버: {NODE_NAME}</p><p><a href='/api/events'>행사 목록(JSON)</a></p>"
    )
    return Response(html, mimetype="text/html")


@app.get("/api/events")
@retry_db
def list_events():
    cached = cache_get("events:all")
    if cached is not None:
        return Response(cached, mimetype="application/json", headers={"X-App-Cache": "HIT"})
    with db() as conn, conn.cursor() as cur:
        cur.execute("SELECT id, title, capacity, remaining, opens_at FROM events ORDER BY id")
        rows = [
            {"id": r[0], "title": r[1], "capacity": r[2], "remaining": r[3], "opens_at": r[4].isoformat()}
            for r in cur.fetchall()
        ]
    body = json.dumps({"events": rows}, ensure_ascii=False)
    cache_set("events:all", body)
    return Response(body, mimetype="application/json", headers={"X-App-Cache": "MISS"})


@app.get("/api/events/<int:event_id>")
@retry_db
def get_event(event_id):
    key = f"events:{event_id}"
    cached = cache_get(key)
    if cached is not None:
        return Response(cached, mimetype="application/json", headers={"X-App-Cache": "HIT"})
    with db() as conn, conn.cursor() as cur:
        cur.execute("SELECT id, title, capacity, remaining, opens_at FROM events WHERE id = %s", (event_id,))
        r = cur.fetchone()
    if r is None:
        return jsonify(error="not_found"), 404
    body = json.dumps(
        {"id": r[0], "title": r[1], "capacity": r[2], "remaining": r[3], "opens_at": r[4].isoformat()},
        ensure_ascii=False,
    )
    cache_set(key, body)
    return Response(body, mimetype="application/json", headers={"X-App-Cache": "MISS"})


@app.post("/api/events/<int:event_id>/reserve")
@retry_db
def reserve(event_id):
    data = request.get_json(silent=True) or {}
    user_id = str(data.get("user_id", ""))
    if not USER_ID_RE.match(user_id):
        RESV.labels("bad_request").inc()
        return jsonify(error="invalid_user_id"), 400

    # 한 트랜잭션 안에서 (1) 중복 예약 차단 (2) 남은 좌석 차감.
    # 차감은 remaining > 0 조건이 붙은 UPDATE 한 문장이라 동시에 들어와도 음수가 되지 않는다.
    with db() as conn, conn.cursor() as cur:
        cur.execute(
            "INSERT INTO reservations (event_id, user_id) VALUES (%s, %s) "
            "ON CONFLICT (event_id, user_id) DO NOTHING RETURNING id",
            (event_id, user_id),
        )
        inserted = cur.fetchone()
        if inserted is None:
            conn.rollback()
            RESV.labels("duplicate").inc()
            return jsonify(error="already_reserved"), 409
        cur.execute(
            "UPDATE events SET remaining = remaining - 1 "
            "WHERE id = %s AND remaining > 0 AND opens_at <= now() RETURNING remaining",
            (event_id,),
        )
        left = cur.fetchone()
        if left is None:
            conn.rollback()
            RESV.labels("sold_out").inc()
            return jsonify(error="sold_out_or_not_open"), 409
        reservation_id = inserted[0]

    cache_del("events:all", f"events:{event_id}")
    RESV.labels("ok").inc()
    return jsonify(reservation_id=reservation_id, remaining=left[0]), 201


@app.get("/healthz")
def healthz():
    return jsonify(status="ok", node=NODE_NAME)


@app.get("/readyz")
@retry_db
def readyz():
    with db() as conn, conn.cursor() as cur:
        cur.execute("SELECT 1")
        cur.fetchone()
    return jsonify(status="ready", node=NODE_NAME)


@app.get("/metrics")
def metrics():
    # Gunicorn 워커가 여러 개라 워커별 지표를 합쳐서 내보낸다.
    if "PROMETHEUS_MULTIPROC_DIR" in os.environ:
        registry = CollectorRegistry()
        multiprocess.MultiProcessCollector(registry)
        return Response(generate_latest(registry), mimetype=CONTENT_TYPE_LATEST)
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)
