# S1 장애: 새벽에 서버 일부가 멈춘다

> 실제 실행은 이 절차를 자동화한 `scripts/s1.ps1` 로 했다(배경 부하 5분, 주입 A 91초, 주입 B 61초). 결과는 `RECORD.md`.

## 상황 설정

예약 오픈 전날 새벽, 두 가지가 겹친다고 가정한다.

- 주입 A: app01 의 앱 프로세스가 응답 없이 멈춘다(프로세스는 살아 있고 연결은 받지만 답이 없는 상태).
- 주입 B: VIP 를 가진 lb01 의 Nginx 프로세스가 죽는다(서버는 켜져 있다).

**대응 목표**: 사람이 손대지 않아도 10초 안에 정상 응답으로 돌아오고, 장애 구간 실패율이 1% 미만일 것.

같은 주입을 설계 변경 전(`ha_profile = "baseline"`)과 후(`"tuned"`)에 똑같이 넣어 수치를 비교한다.
명령 앞의 `date +%T` 가 찍는 시각을 `RECORD.md` 타임라인에 옮겨 적는다.

## 1단계: 변경 전 상태로 맞춘다

`terraform.tfvars` 에 `ha_profile = "baseline"` 을 넣고 `terraform plan -out tfplan` → `terraform apply tfplan`.
Nginx 타임아웃 60초, Keepalived 는 Nginx 를 감시하지 않는 상태가 된다.

## 2단계: 배경 부하와 탐침 (db02, 터미널 2개)

```
cd /opt/jarion/tests
./run.sh steady s1-before -e RATE=50 -e DURATION=8m -e TARGET=/
```
```
cd /opt/jarion/tests
python3 probe.py http://192.168.50.10/ results/s1-before.csv --timeout 3
```
경로 `/` 는 캐시를 거치지 않아 앱 장애가 그대로 보인다.

## 3단계: 주입 A (부하 시작 1분 뒤)

```
ssh -p 2211 ubuntu@<공용IP> "date +%T; sudo systemctl kill -s STOP jarion-app"
```
2분 동안 관찰한다. 탐침 출력, Prometheus Alerts 화면(AppDown, HighErrorRate)을 캡처한다.
수동 복구(변경 전에는 사람이 해야 한다):
```
ssh -p 2211 ubuntu@<공용IP> "date +%T; sudo systemctl kill -s CONT jarion-app"
```

## 4단계: 주입 B (복구 1분 뒤)

```
ssh -p 2201 ubuntu@<공용IP> "date +%T; sudo systemctl stop nginx"
```
변경 전에는 VIP 가 넘어가지 않아 전체가 끊긴다. 1분 관찰 후 수동 복구:
```
ssh -p 2201 ubuntu@<공용IP> "date +%T; sudo systemctl start nginx"
```
부하가 끝나면 탐침을 Ctrl+C 로 끝내고 요약을 캡처한다.

## 5단계: 설계 변경 (Terraform)

`terraform.tfvars` 에서 `ha_profile` 줄을 지우거나 `"tuned"` 로 바꾼다.
```
terraform plan -out tfplan
```
plan 에 아래 값이 바뀌는 것이 보인다. **이 화면이 "Terraform 변경 내역" 증거다.**

| 설정 | 변경 전 | 변경 후 | 의미 |
|---|---|---|---|
| PROXY_CONNECT_TIMEOUT | 60s | 1s | 죽은 서버를 1초 만에 포기 |
| PROXY_READ_TIMEOUT | 60s | 2s | 답 없는 서버를 2초 만에 포기 |
| PROXY_NEXT_UPSTREAM_TRIES | 0 | 2 | 다른 서버로 한 번 더 시도 |
| UPSTREAM_FAIL_TIMEOUT | 10s | 60s | 실패한 서버를 60초 동안 제외 |
| HA_TRACK_NGINX | false | true | Nginx 가 죽으면 VIP 를 넘김 |

```
terraform apply tfplan
```

## 6단계: 같은 주입을 다시 넣는다

2~4단계를 이름표만 `s1-after` 로 바꿔 반복한다. 이번에는 수동 복구 없이 탐침이 스스로 `정상` 으로 돌아오는지 본다.
주입 B 뒤에는 VIP 가 lb02 로 넘어가 있다. 확인:
```
ssh -p 2202 ubuntu@<공용IP> "ip -4 addr | grep 192.168.50.10; sudo journalctl -u keepalived -n 10 --no-pager"
```
끝나면 멈춘 앱과 Nginx 를 되살린다(`kill -s CONT`, `systemctl start nginx`).

## 7단계: 기록

`RECORD.md` 의 타임라인, 전후 수치, 포스트모템을 채운다. 수치는 아래에서 가져온다.

- 실패율, p95: `results/steady-s1-before-*.txt`, `results/steady-s1-after-*.txt`
- 가장 긴 중단: 탐침 요약
- 탐지 시각: Prometheus Alerts 의 Active Since
