# 증빙

2026-12-12 에 Solid Cloud 에 배포해 실행한 기록이다. 공용 IP 는 `<PUBLIC_IP>` 로 바꾸거나 가렸다.
`logs/` 의 `[날짜 시각]` 은 한국 시간이고, 서버가 찍은 시각은 UTC 다(KST = UTC + 9시간).

## logs/ (실행 로그)

| 파일 | 내용 | 리포트 |
|---|---|---|
| `stage3-perf.txt` | 성능 측정: 개선 전후, 500·2,000·4,000 RPS, 오픈 시각, CPU, 캐시 적중 | 6.1, 6.2 |
| `stage4-availability.txt` | LB·앱·DB 페일오버, RPO 확인, 백업·복구 리허설, SLO | 6.3 ~ 6.5 |
| `s1-outage.txt` | 시나리오 S1 전 과정 | 8.1 |
| `s4-secret-leak.txt` | 시나리오 S4 전 과정 | 8.2 |
| `stage6-reproduce.txt` | destroy 후 재배포 (실패한 첫 시도와 수정 후 성공한 두 번째 시도) | 5.3 |
| `stage7-checks.txt` | 본인 PC 의 terraform version, fmt, validate | 5.3 |
| `policy-and-static-checks.txt` | Conftest(실제 plan, 위반 입력), tflint, Checkov, gitleaks. AI 작업 환경에서 실행 | 7.2, 7.3 |
| `plan-sanitized.json` | 실제 plan 에서 정책이 보는 항목만 남긴 파일(비밀번호 없음) | 7.3 |
| `plan-*.txt`, `apply-*.txt`, `destroy*.txt` | 각 단계의 Terraform 변경 내역과 적용 출력 | 5.3, 6.1, 8장 |

## results/ (원본 결과)

db02 의 `/opt/jarion/tests/results` 를 복사한 것이다. k6 요약(`*.json`, `*.txt`), 탐침 CSV(`*-failover-*.csv`, `s1-*.csv`, `s4-service.csv`, `db-failover.csv`).
`read-ramp-baseline-4000-*.txt`(8 MB, 오류 경고 줄 반복)와 `steady-s1-before-*.txt` 는 크기 때문에 뺐다. 같은 시험의 요약은 `.json` 과 `logs/` 에 있다.

## 캡처 (이 폴더의 png)

| 파일 | 내용 |
|---|---|
| `1-1`, `1-2` | 최초 plan(21 to add), apply 완료 |
| `2-1` (2장) | 브라우저로 본 서비스 화면 |
| `2-2`, `2-4` | 스모크 테스트, DB 복제 상태와 호스트 방화벽 |
| `3-1`, `3-2-*`, `3-5` | 성능 프로필 변경 plan, 개선 전 측정 화면, 초과 예약 없음 |
| `issue1-*`, `issue2-*`, `issue3-*` | 배포 중 만난 문제 세 가지(CPU 한도, 디스크 한도, SSH 접속 불가)의 오류 화면 |
| `sec-admin-cidr-narrow-*` | 관리 포트 허용 대역을 10.0.0.10/32 로 좁힌 plan, apply, 재접속 |

3단계 중반 이후는 스크립트로 실행해 화면 캡처 대신 로그를 남겼다.
