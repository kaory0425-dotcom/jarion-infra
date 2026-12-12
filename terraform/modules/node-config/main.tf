# 노드 한 대에 설정 파일 묶음을 올리고 setup.sh 를 실행한다.
# 설정값·파일·비밀값 중 하나라도 바뀌면 다시 실행된다(스크립트는 멱등이다).

terraform {
  required_version = ">= 1.5.0"
}

resource "terraform_data" "this" {
  triggers_replace = {
    instance_id  = var.instance_id
    settings     = var.settings
    files_hash   = sha256(jsonencode(var.files))
    secrets_hash = sha256(jsonencode(var.secrets))
  }

  connection {
    type        = "ssh"
    host        = var.host
    port        = var.port
    user        = "ubuntu"
    private_key = var.private_key
    timeout     = "10m"
  }

  # 첫 부팅 설정(cloud-init)이 끝날 때까지 기다린다
  provisioner "remote-exec" {
    inline = [
      "cloud-init status --wait > /dev/null 2>&1 || true",
      "test -d /opt/jarion/stage",
    ]
  }

  provisioner "file" {
    content     = jsonencode(var.files)
    destination = "/opt/jarion/stage/bundle.json"
  }

  provisioner "file" {
    content     = join("\n", concat([for k in sort(keys(var.settings)) : "${k}=\"${var.settings[k]}\""], [""]))
    destination = "/opt/jarion/stage/node.env"
  }

  # 비밀값이 들어 있어 이 단계의 출력은 Terraform 이 숨긴다
  provisioner "file" {
    content     = join("\n", concat([for k in sort(keys(var.secrets)) : "${k}=\"${var.secrets[k]}\""], [""]))
    destination = "/opt/jarion/stage/secrets.env"
  }

  provisioner "remote-exec" {
    inline = [
      "chmod 0600 /opt/jarion/stage/secrets.env",
      "/usr/local/bin/jarion-unpack",
      "sudo bash /opt/jarion/stage/setup.sh",
    ]
  }
}
