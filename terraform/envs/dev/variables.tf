variable "aws_region" {
  description = "배포 리전"
  type        = string
  default     = "ap-southeast-2"
}

variable "name_prefix" {
  description = "모든 리소스 이름 접두사 (bootstrap과 같아야 함)"
  type        = string
  default     = "csb"
}

variable "log_retention_days" {
  description = "CloudTrail 로그 보관 일수"
  type        = number
  default     = 365
}
