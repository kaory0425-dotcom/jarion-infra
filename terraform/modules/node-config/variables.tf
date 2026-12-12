variable "instance_id" {
  description = "대상 인스턴스 ID. 인스턴스가 다시 만들어지면 설정도 다시 올린다"
  type        = string
}

variable "host" {
  description = "SSH 접속 주소 (가상 라우터 공용 IP)"
  type        = string
}

variable "port" {
  description = "SSH 접속 포트 (노드별 포트포워딩 포트)"
  type        = number
}

variable "private_key" {
  description = "SSH 개인키 내용"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.private_key) > 0
    error_message = "SSH 개인키를 읽지 못했다. ssh_private_key_path 를 확인한다."
  }
}

variable "settings" {
  description = "노드 설정값 (비밀 아님). node.env 로 올라간다"
  type        = map(string)
}

variable "files" {
  description = "올릴 파일 묶음 (파일 이름 => base64 내용)"
  type        = map(string)
}

variable "secrets" {
  description = "노드 비밀값. secrets.env 로 올라가고 root 만 읽을 수 있게 저장된다"
  type        = map(string)
  sensitive   = true
}
