"""Gunicorn 설정. 워커 수와 스레드 수는 환경변수로 바꾼다."""
import os

from prometheus_client import multiprocess

bind = os.environ.get("BIND", "0.0.0.0:8000")
workers = int(os.environ.get("GUNICORN_WORKERS", "2"))
threads = int(os.environ.get("GUNICORN_THREADS", "4"))
worker_class = "gthread"
timeout = 30
graceful_timeout = 20
keepalive = 30
accesslog = None
errorlog = "-"


def child_exit(server, worker):
    """워커가 죽으면 그 워커의 지표 파일을 정리한다."""
    multiprocess.mark_process_dead(worker.pid)
