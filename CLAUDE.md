# 작업 규칙 (AI 도구용 지침)

이 저장소에서 AI 도구가 지켜야 하는 규칙이다. 설계는 `docs/SPEC.md`를 따른다.

## 반드시 지킬 것

- 인프라 자원은 Terraform(`terraform/`)으로만 만든다. 콘솔 수동 생성 금지.
- provider는 `cloudstack/cloudstack ~> 0.5.0`. 스키마에 없는 속성을 추측해서 쓰지 않는다.
- 학생 한도 6 vCPU / 12 GB를 넘지 않는다. 인스턴스는 최대 6대, 오퍼링은 Small 또는 Medium.
- API 키, 비밀번호, 실제 `terraform.tfvars`, `*.tfstate`, 개인키를 만들거나 출력하거나 커밋하지 않는다.
  비밀번호는 `random_password`로 생성하고 `sensitive`로 다룬다.
- SSH(관리 포트)는 `0.0.0.0/0`에 열지 않는다. DB·Redis 포트는 밖으로 포워딩하지 않는다.
- 측정값, 타임라인, 캡처는 사람이 실제로 실행한 결과만 쓴다. AI가 수치를 지어내지 않는다.
- 실제 개인정보를 쓰지 않는다. 테스트 사용자 ID는 `u000001` 형식의 가짜 값이다.
- 보안 사고 재현은 본인 환경 안에서, 더미 시크릿과 문서용 주소(203.0.113.0/24)만 쓴다.

## 변경할 때마다 통과해야 하는 것

```bash
cd terraform
terraform fmt -check -recursive
terraform validate
tflint
checkov -d . --external-checks-dir policy/checkov
conftest verify -p policy
```

## 실행 권한

- `terraform apply`, `terraform destroy`는 사람이 plan을 읽고 직접 실행한다. AI는 자동 실행하지 않는다.
- AI가 제안한 코드는 위 검사를 통과하고, 사람이 설명할 수 있을 때만 반영한다.
- AI가 틀린 부분은 `ai-log.md`에 남긴다.
