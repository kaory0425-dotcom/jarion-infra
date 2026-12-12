# tflint 설정. CloudStack 전용 규칙 모음은 없어서 Terraform 언어 규칙을 가장 엄격한 묶음으로 켠다.
plugin "terraform" {
  enabled = true
  preset  = "all"
}
