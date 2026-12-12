# ---------------------------------------------------------------------------
# 접속 정보 (terraform.tfvars 에 채운다)
# ---------------------------------------------------------------------------

variable "api_url" {
  description = "CloudStack API 엔드포인트"
  type        = string
  default     = "https://dku.kloud.zone/client/api"
}

variable "api_key" {
  description = "CloudStack API Key. 콘솔 우측 상단 프로필 > 사용자 상세 > API 키 생성"
  type        = string
  sensitive   = true
}

variable "secret_key" {
  description = "CloudStack Secret Key"
  type        = string
  sensitive   = true
}

variable "name_prefix" {
  description = "학번. VM·네트워크 이름과 owner 태그에 쓴다"
  type        = string

  validation {
    condition     = can(regex("^[0-9A-Za-z-]{2,20}$", var.name_prefix))
    error_message = "name_prefix 는 영문·숫자·하이픈 2~20자여야 한다."
  }
}

variable "ssh_public_key_path" {
  description = "VM에 넣을 SSH 공개키 파일 경로"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "ssh_private_key_path" {
  description = "설정 배포에 쓸 SSH 개인키 파일 경로. 파일 내용은 state 에 저장되지 않는다"
  type        = string
  default     = "~/.ssh/id_ed25519"
}

# ---------------------------------------------------------------------------
# 플랫폼 값 (Solid Cloud 기본값. 보통 바꾸지 않는다)
# ---------------------------------------------------------------------------

variable "zone_name" {
  description = "CloudStack Zone 이름"
  type        = string
  default     = "DKU"
}

variable "template_name" {
  description = "VM 템플릿 이름"
  type        = string
  default     = "Ubuntu_24.04"
}

variable "template_filter" {
  description = "템플릿 검색 범위"
  type        = string
  default     = "featured"
}

variable "network_offering" {
  description = "격리 네트워크 오퍼링"
  type        = string
  default     = "DefaultIsolatedNetworkOfferingWithSourceNatService"
}

variable "network_cidr" {
  description = "서비스 전용 격리 네트워크 대역"
  type        = string
  default     = "192.168.50.0/24"

  validation {
    condition     = can(cidrhost(var.network_cidr, 32))
    error_message = "network_cidr 는 /26 이상으로 넓은 올바른 CIDR 이어야 한다."
  }
}

variable "public_ip_address" {
  description = "가상 라우터 공용 IP. 비워 두면 이 네트워크의 Source NAT IP를 자동으로 찾는다. 자동 조회가 실패할 때만 콘솔에서 확인한 값을 넣는다"
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# 크기 (학생 한도: 동시 6 vCPU / 12 GB. Small 6대가 한도와 같다)
# ---------------------------------------------------------------------------

variable "offering_lb" {
  description = "로드밸런서 노드 오퍼링"
  type        = string
  default     = "Small"

  validation {
    condition     = contains(["Small", "Medium"], var.offering_lb)
    error_message = "오퍼링은 Small 또는 Medium 만 허용한다."
  }
}

variable "offering_app" {
  description = "애플리케이션 노드 오퍼링"
  type        = string
  default     = "Small"

  validation {
    condition     = contains(["Small", "Medium"], var.offering_app)
    error_message = "오퍼링은 Small 또는 Medium 만 허용한다."
  }
}

variable "offering_db" {
  description = "데이터 노드 오퍼링"
  type        = string
  default     = "Small"

  validation {
    condition     = contains(["Small", "Medium"], var.offering_db)
    error_message = "오퍼링은 Small 또는 Medium 만 허용한다."
  }
}

variable "root_disk_size" {
  description = "루트 디스크 크기(GB). 이 플랫폼은 20 보다 크게 줘도 20 으로 만들어진다"
  type        = number
  default     = 20
}

variable "enable_anti_affinity" {
  description = "같은 역할의 두 노드를 서로 다른 물리 호스트에 두도록 요청한다. 호스트 수가 부족하면 생성이 실패하므로 기본은 끈다"
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# 접근 제어
# ---------------------------------------------------------------------------

variable "admin_allowed_cidrs" {
  description = "SSH(운영 경로)를 허용할 출발지 대역. 기본은 학교 VPN 대역"
  type        = list(string)
  default     = ["10.8.0.0/24"]

  validation {
    condition     = !contains(var.admin_allowed_cidrs, "0.0.0.0/0")
    error_message = "SSH 를 0.0.0.0/0 에 열 수 없다."
  }
}

variable "service_allowed_cidrs" {
  description = "서비스 포트(80)를 허용할 출발지 대역. 서비스는 누구나 쓰는 것이 목적이라 기본은 전체다"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "egress_lockdown" {
  description = "true 면 VM에서 밖으로 나가는 TCP 80/443 을 막는다 (보안 사고 격리용). 패키지 설치가 끝난 뒤에만 켠다"
  type        = bool
  default     = false
}

variable "entry_mode" {
  description = "서비스 진입 방식. vip = Keepalived VIP로 포트포워딩(기본), vr_lb = 가상 라우터의 로드밸런서 규칙 사용(VIP 포워딩이 안 되는 환경용 대안)"
  type        = string
  default     = "vip"

  validation {
    condition     = contains(["vip", "vr_lb"], var.entry_mode)
    error_message = "entry_mode 는 vip 또는 vr_lb 여야 한다."
  }
}

# ---------------------------------------------------------------------------
# 동작 프로필 (개선 전후를 같은 코드로 재현하기 위한 스위치)
# ---------------------------------------------------------------------------

variable "perf_profile" {
  description = "성능 프로필. baseline = 캐시 없음·워커 2개, tuned = Nginx 마이크로 캐시 + Redis 캐시 + 워커 3개"
  type        = string
  default     = "tuned"

  validation {
    condition     = contains(["baseline", "tuned"], var.perf_profile)
    error_message = "perf_profile 은 baseline 또는 tuned 여야 한다."
  }
}

variable "ha_profile" {
  description = "가용성 프로필. baseline = Nginx·Keepalived 기본값, tuned = 짧은 타임아웃 + 재시도 + Nginx 프로세스 감시"
  type        = string
  default     = "tuned"

  validation {
    condition     = contains(["baseline", "tuned"], var.ha_profile)
    error_message = "ha_profile 은 baseline 또는 tuned 여야 한다."
  }
}

variable "db_primary" {
  description = "지금 primary 인 DB 노드. DB 페일오버 뒤 db02 로 바꿔 적용한다"
  type        = string
  default     = "db01"

  validation {
    condition     = contains(["db01", "db02"], var.db_primary)
    error_message = "db_primary 는 db01 또는 db02 여야 한다."
  }
}

variable "reserve_rate" {
  description = "예약 요청 대기열이 초당 통과시키는 건수"
  type        = number
  default     = 100
}

variable "reserve_burst" {
  description = "예약 요청 대기열 길이. 이보다 많이 밀리면 429 로 돌려보낸다"
  type        = number
  default     = 200
}

variable "backup_interval_min" {
  description = "논리 백업 주기(분). 백업 기준 RPO 목표"
  type        = number
  default     = 15
}

variable "k6_version" {
  description = "부하 발생기 k6 버전 (고정)"
  type        = string
  default     = "0.55.0"
}

variable "k6_sha256" {
  description = "k6 linux-amd64 tar.gz 의 SHA-256. 버전을 바꾸면 함께 바꾼다"
  type        = string
  default     = "47a43a8dbb4c1f5d5bd7b8ed6a1b8c83b35546acf989b78400b4e6ce3adaf628"
}
