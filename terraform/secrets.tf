# 비밀번호는 사람이 정하지 않고 Terraform 이 만든다. 값은 state 에만 있고 코드·tfvars 에는 없다.
# 교체: terraform apply -replace=random_password.db_app  (해당 노드에 새 값이 배포된다)

resource "random_password" "db_app" {
  length  = 24
  special = false
}

resource "random_password" "db_repl" {
  length  = 24
  special = false
}

resource "random_password" "redis" {
  length  = 24
  special = false
}

# VRRP 인증 문자열은 프로토콜 제한으로 8자까지만 쓴다.
resource "random_password" "vrrp" {
  length  = 8
  special = false
}
