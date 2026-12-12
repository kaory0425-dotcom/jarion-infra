# 자리온(JariOn)

교내 행사 선착순 예약 서비스의 인프라. 인프라 설계 및 구축(2026-2) 최종 과제.

- 학번·이름: 32210577 김민승
- 공개 저장소: https://github.com/kaory0425-dotcom/jarion-infra

## 한눈에 보기

| 항목 | 내용 |
|---|---|
| 우선순위 | 1순위 성능·확장, 2순위 가용성 |
| 환경 | DKU Solid Cloud(Apache CloudStack), Terraform `cloudstack/cloudstack ~> 0.5.0` |
| 구성 | Small VM 6대: Nginx+Keepalived 2, Flask API 2, PostgreSQL primary+Redis 1, PostgreSQL standby+Prometheus 1 |
| 시나리오 | S1 장애, S4 보안 사고 |

![아키텍처](docs/img/architecture.png)

## 주요 수치 (2026-12-12 측정)

| 항목 | 목표 | 결과 |
|---|---|---|
| 조회 500 RPS | p95 ≤ 300 ms, 에러 < 1% | p95 1.24 ms, 에러 0% |
| 한계 탐색 4,000 RPS | - | 캐시 없음: 에러 24% → 캐시 있음: p95 0.79 ms, 에러 0% |
| 같은 부하(2,000 RPS)의 p95 | - | 37.7 ms → 0.8 ms |
| 초과 예약 | 0건 | 좌석 500 에 약 3,500건 시도, 성공 500건 |
| LB 페일오버 | ≤ 10초 | 평균 1.4초 (3회) |
| 앱 한 대 멈춤 | ≤ 10초 | 중단 0초 |
| DB 승격 | RTO ≤ 5분, RPO ≤ 1분 | 5.6초(반응 5초 포함), 422건 중 유실 0 |
| 백업 복구 리허설 | 성공 | 4.55초, 행 수 일치 |
| 가용성 (5분 일정 부하) | 99.9% | 100% (15,001건) |
| S1: 설계 변경 전 → 후 실패율 | 장애 구간 < 1% | 34.92% → 0.34% |
| S4: 탐지 → 격리 / 비밀번호 교체 | 15분 / 30분 | 8초 / 49초 (스크립트 실행 기준), 서비스 실패 0건 |
| destroy 후 재배포 | 한 번에 성공 | 21개 자원, 5분 24초 |
| 월 비용 추정 | - | 약 $114 (사용자당 약 $0.0057) |

## 폴더

```
├─ README.md
├─ CLAUDE.md            AI 도구용 작업 규칙
├─ ai-log.md            AI 활용 기록
├─ THIRD_PARTY.md       사용한 오픈소스와 라이선스
├─ docs/                REPORT.md, REPORT.pdf, RUNBOOK.md(따라 하기), SPEC.md(설계 스펙), img/
├─ terraform/           인프라 코드, 노드 설정(files/), 정책(policy/)
├─ app/                 예약 API (Flask)
├─ tests/               부하 시험(k6), 가용성 탐침
├─ scenarios/           S1, S4 진행 방법과 기록
├─ scripts/             측정·시나리오 자동 실행 스크립트 (PowerShell + 서버 쪽 셸)
├─ evidence/            캡처, 실행 로그(logs/), 원본 결과(results/)
└─ .github/workflows/   push 시 자동 검사
```

## 실행 방법

VPN 연결, Terraform 1.5 이상, SSH 키(`~/.ssh/id_ed25519`)가 필요하다.

```
cd terraform
cp terraform.tfvars.example terraform.tfvars   # api_key, secret_key, name_prefix(학번) 입력
terraform init
terraform plan -out tfplan
terraform apply tfplan                         # 15~20분
terraform output
```

확인과 측정은 `docs/RUNBOOK.md` 를 따른다. 측정은 `scripts/stage3.ps1` ~ `stage7.ps1`, `s1.ps1`, `s4.ps1` 로 자동 실행할 수 있다. 끝나면 `terraform destroy` 로 정리한다.

관리 포트는 `admin_allowed_cidrs` 에 넣은 주소에서만 열린다. 학교 VPN 은 서버에 `10.0.0.10` 으로 보이므로 `terraform.tfvars` 에 `admin_allowed_cidrs = ["10.0.0.10/32"]` 를 넣는다.

## 검사

```
cd terraform
terraform fmt -check -recursive && terraform validate
tflint --init && tflint --recursive
checkov -d . --framework terraform --external-checks-dir policy/checkov --compact
conftest verify -p policy
```

## 주의

`terraform.tfvars`, `*.tfstate`, 개인키는 이 저장소에 없다. 만들어도 커밋하지 않는다(`.gitignore`).
