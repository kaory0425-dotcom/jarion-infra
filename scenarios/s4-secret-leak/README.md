# S4 보안 사고: 비정상 외부 통신과 시크릿 유출 의심

> 실제 실행은 이 절차를 자동화한 `scripts/s4.ps1` 로 했다. 결과는 `RECORD.md`.

## 안전 규칙

- 본인 환경 안에서만 재현한다. 실제 공격 도구, 악성코드, 실제 키를 쓰지 않는다.
- 시크릿은 `plant.sh` 가 그 자리에서 만드는 가짜 문자열(`DUMMY-NOT-A-REAL-KEY-...`)이다.
- "외부 통신"의 목적지 203.0.113.10 은 문서 예시용으로 예약된 대역(RFC 5737)이라 어떤 시스템에도 닿지 않는다.
- 캡처에 더미 값이 보이면 뒷부분을 가린다.

## 상황 설정

app02 에서 누군가 디버깅하다 환경 파일 사본을 홈 폴더에 남겼고, 정체 모를 타이머가 20초마다 밖으로 접속을 시도한다.
app02 에는 실제 DB·Redis 비밀번호가 들어 있으므로 이 비밀번호들도 유출된 것으로 본다.

**대응 목표**: 탐지 후 15분 안에 격리(밖으로 나가는 통신 차단), 30분 안에 제거와 비밀번호 3종 교체 완료, 서비스 중단 없음.

## 1단계: 재현 (app02)

PC 에서 스크립트를 올리고 실행한다.
```
scp -P 2212 scenarios/s4-secret-leak/*.sh ubuntu@<공용IP>:/tmp/
ssh -p 2212 ubuntu@<공용IP> "sudo bash /tmp/plant.sh"
```
출력된 시각이 사고 시작 시각이다. 3~5분 기다린다(통신 기록이 쌓인다).

## 2단계: 탐지와 조사

```
ssh -p 2212 ubuntu@<공용IP> "sudo bash /tmp/detect.sh 30" | tee evidence/s4-detect-before.txt
```
확인할 것: 203.0.113.10:443 으로 나간 연결 횟수, 최근 생긴 타이머와 스크립트, 시크릿이 든 파일과 그 권한(누구나 읽을 수 있는지).
다른 노드도 같은 스크립트로 본다(영향 범위 확인). 예: app01 은 포트 2211.
**캡처: detect 출력(더미 값 가림).**

## 3단계: 격리 (Terraform)

`terraform.tfvars` 에 `egress_lockdown = true` 를 넣는다.
```
terraform plan -out tfplan
terraform apply tfplan
```
plan 에 `cloudstack_egress_firewall.main` 의 tcp 80/443 규칙이 빠지는 것이 보인다. **캡처: plan (Terraform 변경 내역).**

차단 확인(app02 에서 밖으로 나가는 요청이 시간 초과되어야 한다).
```
ssh -p 2212 ubuntu@<공용IP> "date +%T; curl -m 5 -sI http://archive.ubuntu.com | head -1 || echo 차단됨"
```
서비스가 계속 되는지도 본다: `curl -s http://<공용IP>/api/events | head -c 80`

## 4단계: 제거 (app02)

증거(2단계 출력)를 확보한 뒤 지운다.
```
ssh -p 2212 ubuntu@<공용IP> "sudo bash /tmp/cleanup.sh"
```

## 5단계: 비밀번호 교체 (Terraform)

유출됐다고 본 3종을 새로 만들고 배포한다. 값은 Terraform 이 만들고 화면에 나오지 않는다.
```
terraform plan -out tfplan -replace=random_password.db_app -replace=random_password.redis -replace=random_password.db_repl
terraform apply tfplan
```
**캡처: plan 에서 random_password 3개가 replace 되고 설정 배포가 다시 도는 부분.**
앱은 한 대씩 재시작하므로 서비스는 유지된다. 탐침을 돌려 두고 확인하면 좋다(db02 에서 `python3 probe.py http://192.168.50.10/api/events results/s4-rotate.csv`).

옛 비밀번호가 더는 통하지 않는지 확인한다. 교체 **전에** `save`, 교체 **후에** `check` 를 실행한다(비밀번호는 화면에 나오지 않는다).
```
ssh -p 2212 ubuntu@<공용IP> "sudo bash /tmp/old-password.sh save"     # 5단계 apply 전에
ssh -p 2212 ubuntu@<공용IP> "sudo bash /tmp/old-password.sh check"    # 5단계 apply 후에
```
`옛 비밀번호로 시험: 접속 실패`, `새 비밀번호로 시험: 접속 성공` 이 나와야 한다. **캡처.**

## 6단계: 검증

```
ssh -p 2212 ubuntu@<공용IP> "sudo bash /tmp/detect.sh 5" | tee evidence/s4-detect-after.txt
```
203.0.113.x 연결 0건, jarion-sync 타이머 없음, 시크릿 파일 없음이어야 한다.
PC 에서 제출 폴더 전체를 검사한다.
```
gitleaks detect --no-git -c .gitleaks.toml --redact -s .
```
스모크 테스트(db02): `./run.sh smoke s4-after`

## 7단계: 격리 해제 여부 결정

`egress_lockdown = true` 인 동안에는 apt 업데이트가 되지 않는다. 평소에는 잠가 두고 패치할 때만 여는 운영으로 바꿀지, 원래대로 열지 정해 리포트에 적는다.
destroy 후 apply(재현성 확인)를 할 때는 패키지 설치가 필요하므로 `false` 로 되돌린다.

## 8단계: 기록

`RECORD.md` 를 채운다.
