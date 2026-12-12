# 사용한 오픈소스

소스 코드를 가져다 붙인 것은 없다. 아래 소프트웨어를 패키지로 설치해 사용했다.
버전은 Ubuntu 24.04 저장소 기준이며, 실제 설치된 버전은 각 노드에서 `dpkg -l <패키지>` 로 확인한다.

| 이름 | 버전 | 라이선스 | 용도 | 출처 |
|---|---|---|---|---|
| Terraform | 1.17.3 (실행 버전) | BUSL-1.1 | 인프라 배포 (도구로만 사용, 재배포 없음) | https://github.com/hashicorp/terraform |
| terraform-provider-cloudstack | 0.5.x | Apache-2.0 | CloudStack 자원 생성 | https://github.com/apache/cloudstack-terraform-provider |
| terraform-provider-random | 3.6.x | MPL-2.0 | 비밀번호 생성 | https://github.com/hashicorp/terraform-provider-random |
| Ubuntu | 24.04 LTS | 여러 라이선스 | 서버 운영체제 | https://ubuntu.com |
| Nginx | 1.24 | BSD-2-Clause | 부하 분산, 캐시, 요청 제한 | https://nginx.org |
| Keepalived | 2.2 | GPL-2.0-or-later | VIP 이중화 (설치해 실행만 함) | https://www.keepalived.org |
| PostgreSQL | 16 | PostgreSQL License | 데이터베이스, 복제 | https://www.postgresql.org |
| Redis | 7.0 | BSD-3-Clause | 조회 캐시 | https://redis.io |
| Python | 3.12 | PSF-2.0 | 애플리케이션 실행 | https://www.python.org |
| Flask | 3.0 | BSD-3-Clause | 웹 프레임워크 | https://github.com/pallets/flask |
| Gunicorn | 20.1 | MIT | WSGI 서버 | https://github.com/benoitc/gunicorn |
| psycopg2 | 2.9 | LGPL-3.0-or-later (예외 조항 포함) | PostgreSQL 드라이버 (라이브러리로 사용) | https://github.com/psycopg/psycopg2 |
| redis-py | 4.3 | MIT | Redis 클라이언트 | https://github.com/redis/redis-py |
| prometheus-client (Python) | 0.19 | Apache-2.0 | 앱 지표 노출 | https://github.com/prometheus/client_python |
| Prometheus | 2.45 | Apache-2.0 | 지표 수집, 경보 규칙 | https://github.com/prometheus/prometheus |
| node_exporter | 1.7 | Apache-2.0 | 서버 지표 | https://github.com/prometheus/node_exporter |
| k6 | 0.55.0 | AGPL-3.0 | 부하 시험 (도구로 실행만 함) | https://github.com/grafana/k6 |
| TFLint | 0.53 | MPL-2.0 | Terraform 정적 분석 | https://github.com/terraform-linters/tflint |
| Checkov | 3.x | Apache-2.0 | Terraform 정적 분석, 사용자 정의 정책 | https://github.com/bridgecrewio/checkov |
| Conftest (OPA) | 0.56 | Apache-2.0 | Policy as Code | https://github.com/open-policy-agent/conftest |
| gitleaks | 8.21 | MIT | 시크릿 검사 | https://github.com/gitleaks/gitleaks |

## 조건이 있는 라이선스 확인

- **Keepalived (GPL-2.0-or-later)**: 수정하지 않고 Ubuntu 패키지를 설치해 실행만 한다. 설정 파일은 직접 작성했다. 배포물에 Keepalived 코드를 포함하지 않으므로 소스 공개 의무가 생기지 않는다.
- **k6 (AGPL-3.0)**: 수정하지 않은 공식 바이너리를 시험 도구로 실행만 한다. 서비스의 일부로 제공하지 않는다. 직접 작성한 시험 스크립트(`tests/*.js`)는 k6 의 공개 API 만 사용한다.
- **psycopg2 (LGPL)**: 수정 없이 라이브러리로 불러 쓴다.
- **Terraform (BUSL-1.1)**: 인프라 배포 도구로 사용한다. Terraform 과 경쟁하는 서비스를 제공하는 용도가 아니므로 사용 제한에 해당하지 않는다.

## 직접 만든 것

애플리케이션 코드(`app/`), Terraform 코드와 노드 설정 스크립트(`terraform/`), 정책(`terraform/policy/`), 시험 스크립트(`tests/`), 시나리오 스크립트(`scenarios/`)는 이 과제를 위해 새로 작성했다(AI 활용 내역은 `ai-log.md`).
수업 실습 저장소(dku-infra-course/lab1)의 CloudStack provider 사용 방식(Zone·템플릿·오퍼링 조회, Source NAT IP 조회 우회)을 참고했다.

## 데이터와 이름

- 실제 개인정보는 쓰지 않았다. 사용자 ID 는 `u000001` 형식의 가짜 값이다.
- "자리온(JariOn)"은 이 과제를 위해 지은 이름이다.
