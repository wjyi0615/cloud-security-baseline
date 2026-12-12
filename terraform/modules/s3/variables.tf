variable "bucket_name" {
  description = "버킷 이름 (전역적으로 고유해야 함)"
  type        = string
}

variable "force_destroy" {
  description = "버킷에 객체가 남아 있어도 삭제를 허용할지 여부. 로그 버킷은 false 권장"
  type        = bool
  default     = false
}

variable "expiration_days" {
  description = "현재 버전 객체를 삭제할 일수. null이면 삭제하지 않음"
  type        = number
  default     = null
}

variable "noncurrent_version_expiration_days" {
  description = "이전 버전 객체를 삭제할 일수"
  type        = number
  default     = 30
}

variable "additional_policy_json" {
  description = "TLS 강제 정책에 합칠 추가 버킷 정책(JSON). 예: CloudTrail 쓰기 허용"
  type        = string
  default     = null
}

variable "tags" {
  description = "리소스 태그"
  type        = map(string)
  default     = {}
}
