output "id" {
  description = "설정 적용 리소스 ID. 다른 모듈이 순서를 잡을 때 쓴다"
  value       = terraform_data.this.id
}
