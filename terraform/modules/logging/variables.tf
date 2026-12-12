variable "trail_name" {
  description = "CloudTrail 트레일 이름"
  type        = string
}

variable "log_bucket_name" {
  description = "CloudTrail 로그를 저장할 버킷 이름"
  type        = string
}

variable "log_retention_days" {
  description = "로그 보관 일수. 기간이 지나면 자동 삭제"
  type        = number
  default     = 365
}

variable "tags" {
  description = "리소스 태그"
  type        = map(string)
  default     = {}
}
