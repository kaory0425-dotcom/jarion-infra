# 따라 하기 안내서

처음 해 보는 사람 기준으로 순서대로 적었다. 위에서부터 차례로 하면 리포트에 넣을 수치와 캡처가 모두 모인다.
`<공용IP>` 는 `terraform output public_ip` 로 나오는 값이다. 명령은 Windows PowerShell, macOS 터미널 어디서나 같다.

> 캡처 규칙: 찍을 때마다 `evidence/` 에 `단계번호-내용.png` 로 저장한다(예: `3-2-read-ramp-tuned.png`). 공용 IP, API 키, 계정은 가린다.

전체 소요 시간은 4~6시간 정도다. 0~2단계를 먼저 해 보고, 막히면 오류 메시지를 그대로 복사해 둔다.

> **자동 실행.** 3단계 이후는 손으로 하는 절차를 그대로 스크립트로 옮긴 것이 `scripts/` 에 있고, 실제 측정(2026-12-12)은 이 스크립트로 했다. 프로젝트 최상위 폴더에서 `powershell -ExecutionPolicy Bypass -File .\scripts\<이름>.ps1` 로 실행한다. 출력과 Terraform plan·apply 내역은 `evidence\logs` 에 저장된다.
>
> | 스크립트 | 내용 | 실제 소요 |
> |---|---|---|
> | `stage3.ps1` | 성능 (개선 전후, 500·2,000·4,000 RPS, 오픈 시각) | 약 17분 |
> | `stage4.ps1` | LB·앱·DB 페일오버, 백업·복구, SLO | 약 17분 |
> | `s1.ps1` | 시나리오 S1 (변경 전후 같은 주입) | 약 13분 |
> | `s4.ps1` | 시나리오 S4 (재현, 조사, 격리, 제거, 교체, 검증) | 약 8분 |
> | `stage7.ps1` | fmt·validate, 정책 검사용 plan 추리기 | 1분 |
> | `stage6b.ps1` | 전체 삭제 후 재배포, 스모크 테스트 | 약 7분 |
>
> 실행 중에는 PowerShell 창 안을 마우스로 클릭하지 않는다. 클릭하면 "선택" 상태가 되어 실행이 멈춘다(Enter 로 풀린다).

---

## 0. 준비 (한 번만)

1. **VPN 연결.** 배포와 접속은 모두 VPN 안에서 한다.
2. **Terraform 설치 확인.** `terraform -version` 이 1.5 이상이어야 한다.
3. **SSH 키 확인.** 11주차에 만든 키를 그대로 쓴다. 없으면 만든다.
   ```
   ssh-keygen -t ed25519 -N "" -f ~/.ssh/id_ed25519
   ```
   Windows 는 `-f $HOME\.ssh\id_ed25519` 로 적는다.
4. **한도 비우기.** 이 과제는 6 vCPU, 디스크 120 GB 를 쓴다(계정 한도 CPU 8, 디스크 120 GB). 콘솔 Instances 에 Destroyed 상태로 남은 VM 은 Expunge 해야 한도가 풀리고, Storage > Volumes 에 남은 디스크도 지워야 한다. 11~12주차 쿠버네티스 클러스터나 다른 실습 VM 이 남아 있으면 그 폴더에서 `terraform destroy` 로 먼저 지운다. 지우기 어렵다면 슬랙 #민원상담 에 자원 증설을 요청한다.
5. **API 키.** 콘솔 우측 상단 프로필 > 사용자 상세 > API 키 생성. 키는 `terraform.tfvars` 에만 적는다. AI 대화나 캡처에 넣지 않는다.

## 1. 배포

```
cd terraform
cp terraform.tfvars.example terraform.tfvars
```
`terraform.tfvars` 를 열어 `api_key`, `secret_key`, `name_prefix`(학번) 세 줄을 채운다.

```
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -out tfplan
```
plan 마지막 줄이 `Plan: 21 to add` 근처인지 본다(인스턴스 6, 네트워크 1, 방화벽류 3, 보조 IP 1, 비밀번호 4, 설정 배포 6). **캡처 1-1: validate 성공과 plan 요약.**

```
terraform apply tfplan
```
15~20분 걸린다. VM 생성(3~5분) 뒤 각 노드에 패키지를 설치하고 설정을 올린다. 끝나면 `Apply complete!` 가 나온다. **캡처 1-2: Apply complete 와 outputs(IP 가림).**

```
terraform output
```

### 배포가 실패하면

| 증상 | 조치 |
|---|---|
| `No ip address is matching` 또는 공용 IP 조회 오류 | 콘솔 네트워크 화면에서 이 네트워크의 공용 IP 를 확인해 `terraform.tfvars` 에 `public_ip_address = "x.x.x.x"` 를 넣고 다시 `apply` |
| 인스턴스 생성 중 한도(limit) 오류 | 0-4 를 다시 확인한다. `cpu` 면 남은 VM(Destroyed 포함), `primary_storage` 면 남은 디스크가 있다 |
| `dial tcp ...:22xx: i/o timeout` | 방화벽 허용 대역 문제. VPN 게이트웨이가 주소를 바꾸므로 `admin_allowed_cidrs = ["10.0.0.10/32"]` 로 둔다(서버의 `Last login from` 으로 확인한 값) |
| 보조 IP 나 80 포트포워딩에서 오류 | `terraform.tfvars` 에 `entry_mode = "vr_lb"` 를 넣고 다시 `apply` (가상 라우터 로드밸런서로 대체) |
| `timeout - last error: ... ssh` | VPN 이 끊겼거나 키 경로가 다르다. VPN 확인 후 `apply` 를 다시 실행하면 이어서 진행한다 |
| Egress 규칙에서 CIDR 오류 | 오류 메시지를 그대로 기록해 둔다(`main.tf` 의 `cidr_list` 를 `["0.0.0.0/0"]` 로 바꾸면 실습 코드와 같은 방식이 된다) |
| 설정 단계(`setup.sh`)에서 실패 | 출력의 마지막 20줄을 저장한다. `terraform apply` 를 다시 실행하면 실패한 노드만 다시 설정한다 |

오류가 나면 지우지 말고 메시지를 그대로 보관한다. AI 에게 물을 때는 키와 IP 를 지우고 붙인다. 이 과정 자체가 `ai-log.md` 에 적을 내용이다.

## 2. 동작 확인

1. 브라우저에서 `http://<공용IP>/` 와 `http://<공용IP>/api/events` 를 연다. **캡처 2-1.**
2. 노드 접속(예: db02).
   ```
   ssh -p 2222 ubuntu@<공용IP>
   ```
   포트: lb01 2201, lb02 2202, app01 2211, app02 2212, db01 2221, db02 2222.
3. db02 에서 스모크 테스트.
   ```
   cd /opt/jarion/tests
   ./run.sh smoke check
   ```
   `checks 100%` 가 나와야 한다. **캡처 2-2.**
4. Prometheus 화면. PC 에서 새 터미널을 열고 아래를 실행해 둔 채 브라우저로 `http://localhost:9090/targets` 를 연다. 대상 9개가 모두 UP 이어야 한다. **캡처 2-3.**
   ```
   ssh -N -L 9090:127.0.0.1:9090 -p 2222 ubuntu@<공용IP>
   ```
5. 호스트 방화벽과 복제 상태.
   ```
   ssh -p 2221 ubuntu@<공용IP> "sudo ufw status; sudo jarion-db-status"
   ```
   **캡처 2-4.**

## 3. 성능 측정 (개선 전후)

부하는 db02 에서 내부 주소(VIP)로 보낸다. 시험 전에는 항상 데이터를 초기화한다.

### 3-1. 개선 전 (baseline)

`terraform.tfvars` 에 `perf_profile = "baseline"` 을 넣고 적용한다.
```
terraform plan -out tfplan      # 무엇이 바뀌는지 읽는다
terraform apply tfplan
```
**캡처 3-1: plan 에서 CACHE_ENABLED, NGINX_CACHE_ZONE, GUNICORN_WORKERS 가 바뀌는 부분.**

db01 에서 초기화, db02 에서 시험.
```
ssh -p 2221 ubuntu@<공용IP> "sudo jarion-reset"
ssh -p 2222 ubuntu@<공용IP>
cd /opt/jarion/tests
./run.sh read-ramp baseline -e PEAK=500
./run.sh open-rush baseline
```
각각 7분, 1분 반 걸린다. 끝나면 요약에서 `http_reqs`(초당 요청), `http_req_duration p(95)`, `errors`, `dropped_iterations` 를 적는다. **캡처 3-2, 3-3.**

시험이 도는 동안 Prometheus 화면(Graph)에서 아래 식을 그려 병목을 본다. **캡처 3-4.**
```
1 - avg by (node) (rate(node_cpu_seconds_total{mode="idle"}[1m]))
```
가장 먼저 90% 를 넘는 노드가 병목이다.

초과 예약 확인.
```
ssh -p 2221 ubuntu@<공용IP> "sudo jarion-db-status"
```
행사 1 의 예약 수가 정원(500)을 넘지 않아야 한다. **캡처 3-5.**

### 3-2. 개선 후 (tuned)

`terraform.tfvars` 에서 `perf_profile` 줄을 지우거나 `"tuned"` 로 바꾸고 `plan` → `apply`. 초기화 후 같은 시험을 이름표만 바꿔 실행한다.
```
./run.sh read-ramp tuned -e PEAK=500
./run.sh open-rush tuned
```
캐시 적중률. VIP 를 가진 LB(보통 lb01)에서 본다.
```
ssh -p 2201 ubuntu@<공용IP> "sudo jarion-lb-stats 10"
```
Prometheus 에서는 `jarion:app_cache_hit:ratio_1m` 을 그린다. **캡처 3-6.**

목표(500 RPS, p95 300 ms)를 여유 있게 넘기면 `-e PEAK=1000` 처럼 올려 한계를 찾는다. 못 넘기면 넘지 못한 그대로 적고 원인을 분석한다. 그것도 평가 대상이다.

## 4. 가용성 측정

`ha_profile` 은 기본값(tuned) 상태에서 한다. db02 에 터미널 두 개를 열어 둔다.

### 4-1. LB 페일오버

터미널 A(db02): 탐침 시작.
```
cd /opt/jarion/tests
python3 probe.py http://192.168.50.10/ results/lb-failover.csv
```
터미널 B: VIP 를 가진 LB 의 Nginx 를 죽인다.
```
ssh -p 2201 ubuntu@<공용IP> "date +%T; sudo systemctl stop nginx"
```
탐침에 `실패` 가 찍혔다가 `정상` 으로 돌아온다. 20초 뒤 Ctrl+C 를 누르면 `가장 긴 중단` 이 나온다. 이 값이 LB 페일오버 시간이다. **캡처 4-1.** 복구:
```
ssh -p 2201 ubuntu@<공용IP> "sudo systemctl start nginx"
```
세 번 반복해 평균을 낸다.

### 4-2. 앱 노드 장애

탐침을 `results/app-failover.csv` 로 다시 시작하고 app01 을 멈춘다.
```
ssh -p 2211 ubuntu@<공용IP> "date +%T; sudo systemctl kill -s STOP jarion-app"
```
30초 본 뒤 Ctrl+C. 복구: `sudo systemctl kill -s CONT jarion-app`. **캡처 4-2.**

### 4-3. DB 페일오버와 RPO

터미널 A(db02): 쓰기 탐침.
```
ssh -p 2221 ubuntu@<공용IP> "sudo jarion-reset"
python3 probe.py http://192.168.50.10/api/events/3/reserve results/db-failover.csv --write
```
터미널 B: primary 를 죽이고 시각을 적는다.
```
ssh -p 2221 ubuntu@<공용IP> "date +%T; sudo systemctl stop postgresql"
```
터미널 C(db02): 승격.
```
sudo jarion-pg-promote
```
탐침이 `정상` 으로 돌아오면 Ctrl+C. `가장 긴 중단` 이 DB RTO 다(사람이 명령을 치는 시간 포함). 유실 확인:
```
sudo jarion-rpo-check results/db-failover.csv
```
`유실 0건` 이면 RPO 0. **캡처 4-3(탐침 요약, 승격 시간, 유실 건수).**

뒷정리(반드시 한다. 안 하면 primary 가 둘이 된다).
```
ssh -p 2221 ubuntu@<공용IP> "sudo jarion-pg-rejoin 192.168.50.32"
```
`terraform.tfvars` 에 `db_primary = "db02"` 를 넣고 `plan` → `apply`. **캡처 4-4: plan 의 DB_IPS 순서 변경.**

### 4-4. 백업과 복구 리허설

db02 에서:
```
sudo jarion-backup
sudo jarion-restore-drill
```
`복구 소요 시간` 과 행 수 비교가 나온다. **캡처 4-5.** 자동 백업 기록은 `sudo tail /var/log/jarion/backup.log`.

### 4-5. SLO

db02 에서 5분 일정 부하를 걸고 달성 여부를 본다.
```
./run.sh steady slo -e RATE=50 -e DURATION=5m
```
Prometheus 에서 `jarion:availability:ratio_1m`, `jarion:latency_p95_seconds:1m` 을 그리고, Alerts 화면도 찍는다. **캡처 4-6.**

## 5. 시나리오

- S1 장애: `scenarios/s1-outage/README.md`
- S4 보안 사고: `scenarios/s4-secret-leak/README.md`

각 폴더의 `RECORD.md` 에 시각과 수치를 채운다.

## 6. 재현성 (destroy 후 apply)

모든 측정이 끝난 뒤 한다. 결과 파일을 먼저 PC 로 가져온다.
```
scp -P 2222 -r ubuntu@<공용IP>:/opt/jarion/tests/results ./evidence/results
```
```
terraform destroy
terraform apply
```
시작·종료 시각을 적고, 다시 2-3 스모크 테스트를 통과시킨다. **캡처 6-1(destroy 완료), 6-2(apply 완료), 6-3(스모크 통과).**
`terraform.tfvars` 에 `db_primary = "db02"` 가 남아 있으면 지우고 한다.

## 7. 정적 분석과 정책 검사 (본인 PC)

도구 설치: tflint, checkov(`pip install checkov`), conftest, gitleaks. 설치가 어렵다면 GitHub 에 push 해 Actions 결과 화면을 캡처해도 된다.
```
cd terraform
tflint --init && tflint --recursive
checkov -d . --framework terraform --external-checks-dir policy/checkov --compact
conftest verify -p policy
terraform plan -out tfplan
terraform show -json tfplan > plan.json
conftest test plan.json -p policy
```
**캡처 7-1 ~ 7-4.** 일부러 규칙을 어겨 본다: `terraform.tfvars` 에 `service_allowed_cidrs` 는 두고, `access.tf` 의 SSH 규칙 `cidr_list` 를 잠깐 `["0.0.0.0/0"]` 로 바꿔 plan → conftest 하면 실패가 나와야 한다. **캡처 7-5.** 확인 후 반드시 되돌린다. `plan.json` 은 제출하지 않는다.

## 8. 제출 준비

1. 자원 정리: `terraform destroy`.
2. `docs/REPORT.md` 와 `ai-log.md` 를 측정 결과로 채운다.
3. 시크릿 검사(프로젝트 최상위 폴더에서).
   ```
   gitleaks detect --no-git -c .gitleaks.toml --redact -s .
   ```
   `no leaks found` 가 나와야 한다. **캡처 8-1.**
4. 제외 대상 확인: `.terraform/`, `*.tfstate`, `terraform.tfvars`, `plan.json`, `tfplan`, 키 파일.
5. 리포트 PDF 를 `docs/REPORT.pdf` 로 넣는다.
6. 폴더 이름을 `학번_이름_최종과제` 로 바꿔 zip 으로 묶는다.
7. (가산 2점) 공개 GitHub 저장소에 올리고 README 에 주소를 적는다. 올리기 전에 3번 검사를 한 번 더 한다.
