#!/usr/bin/env python3
"""가용성 탐침. 0.2초마다 요청을 한 번 보내고 결과를 CSV로 남긴다.

페일오버 시간(끊긴 구간의 길이)을 재는 데 쓴다. 표준 라이브러리만 사용한다.

사용법
  python3 probe.py http://192.168.50.10/api/events out.csv            # Ctrl+C로 종료
  python3 probe.py http://192.168.50.10/api/events out.csv --seconds 300
  python3 probe.py http://192.168.50.10/api/events/3/reserve out.csv --write   # 쓰기 경로(DB) 확인

종료하면 요약(전체 요청, 실패 수, 가장 긴 중단 구간)을 출력한다.
"""
import argparse
import csv
import json
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime


def one_request(url, write, seq, timeout):
    data = None
    headers = {}
    if write:
        data = json.dumps({"user_id": f"probe{int(time.time())}{seq:06d}"}).encode()
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=headers)
    t0 = time.perf_counter()
    served_by = ""
    detail = ""
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            status = resp.status
            served_by = resp.headers.get("X-Served-By", "")
            body = resp.read()
            if write and status == 201:
                # 성공한 예약 번호를 남겨 두면 페일오버 뒤 유실 여부(RPO)를 확인할 수 있다
                detail = str(json.loads(body).get("reservation_id", ""))
    except urllib.error.HTTPError as exc:
        status = exc.code
        served_by = exc.headers.get("X-Served-By", "") if exc.headers else ""
    except Exception:  # 연결 거부, 타임아웃 등
        status = 0
    return status, (time.perf_counter() - t0) * 1000, served_by, detail


def is_ok(status, write):
    if write:
        return status in (201, 409, 429)  # 매진·중복·요청 제한은 정상 응답이다
    return status == 200


def summarize(rows, write, interval):
    total = len(rows)
    fails = [r for r in rows if not is_ok(r[1], write)]
    longest = 0.0
    start = None
    longest_start = None
    for ts, status, _ms, _by, _detail in rows:
        if not is_ok(status, write):
            if start is None:
                start = ts
        elif start is not None:
            gap = ts - start
            if gap > longest:
                longest, longest_start = gap, start
            start = None
    if start is not None and rows:
        gap = rows[-1][0] - start + interval
        if gap > longest:
            longest, longest_start = gap, start
    avail = 100.0 * (total - len(fails)) / total if total else 0.0
    print("--- 탐침 요약 ---")
    print(f"전체 요청       : {total}")
    print(f"실패            : {len(fails)}")
    print(f"성공률          : {avail:.3f}%")
    print(f"가장 긴 중단    : {longest:.1f}초")
    if longest_start:
        print(f"중단 시작 시각  : {datetime.fromtimestamp(longest_start).strftime('%H:%M:%S.%f')[:-3]}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("url")
    ap.add_argument("out")
    ap.add_argument("--seconds", type=float, default=0, help="0이면 Ctrl+C까지 계속")
    ap.add_argument("--interval", type=float, default=0.2)
    ap.add_argument("--timeout", type=float, default=1.0)
    ap.add_argument("--write", action="store_true", help="POST 예약 요청으로 쓰기 경로를 확인")
    args = ap.parse_args()

    rows = []
    last = None
    t_end = time.time() + args.seconds if args.seconds else None
    seq = 0
    with open(args.out, "w", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["time", "epoch", "status", "ms", "served_by", "reservation_id"])
        try:
            while t_end is None or time.time() < t_end:
                now = time.time()
                status, ms, by, detail = one_request(args.url, args.write, seq, args.timeout)
                seq += 1
                rows.append((now, status, ms, by, detail))
                stamp = datetime.fromtimestamp(now).strftime("%H:%M:%S.%f")[:-3]
                w.writerow([stamp, f"{now:.3f}", status, f"{ms:.1f}", by, detail])
                fh.flush()
                ok = is_ok(status, args.write)
                if last is None or ok != last:  # 상태가 바뀔 때만 화면에 찍는다
                    print(f"{stamp}  status={status}  {'정상' if ok else '실패'}  served_by={by}", flush=True)
                last = ok
                time.sleep(max(0.0, args.interval - (time.time() - now)))
        except KeyboardInterrupt:
            pass
    summarize(rows, args.write, args.interval)


if __name__ == "__main__":
    sys.exit(main())
