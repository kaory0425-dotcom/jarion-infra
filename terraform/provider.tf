# 자격증명은 코드에 적지 않는다. terraform.tfvars(.gitignore 대상)로 받는다.
provider "cloudstack" {
  api_url    = var.api_url
  api_key    = var.api_key
  secret_key = var.secret_key
}
