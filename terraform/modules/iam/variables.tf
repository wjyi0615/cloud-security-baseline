variable "github_owner" {
  description = "GitHub 사용자 또는 조직 이름"
  type        = string
}

variable "github_repo" {
  description = "GitHub 레포 이름"
  type        = string
}

variable "github_owner_id" {
  description = "GitHub 사용자 또는 조직의 숫자 ID (https://api.github.com/users/<이름> 의 id)"
  type        = string
}

variable "github_repo_id" {
  description = "GitHub 레포의 숫자 ID (https://api.github.com/repos/<소유자>/<레포> 의 id)"
  type        = string
}

variable "apply_environment" {
  description = "apply 역할을 쓸 수 있는 GitHub Environment 이름 (승인 절차를 걸어둘 것)"
  type        = string
  default     = "production"
}

variable "create_oidc_provider" {
  description = "GitHub OIDC 공급자를 새로 만들지 여부. 계정에 이미 있으면 false"
  type        = bool
  default     = true
}

variable "name_prefix" {
  description = "역할 이름 접두사"
  type        = string
}

variable "aws_region" {
  description = "CloudTrail 트레일이 있는 리전"
  type        = string
}

variable "trail_name" {
  description = "CI가 관리할 CloudTrail 트레일 이름"
  type        = string
}

variable "state_bucket_arn" {
  description = "Terraform state 버킷 ARN"
  type        = string
}

variable "state_key_prefix" {
  description = "CI가 접근할 state 객체 키 접두사"
  type        = string
  default     = "envs/"
}

variable "managed_bucket_prefix" {
  description = "CI가 만들고 관리할 수 있는 버킷 이름 접두사"
  type        = string
}

variable "log_bucket_name" {
  description = "삭제·변경으로부터 보호할 감사 로그 버킷 이름"
  type        = string
}

variable "tags" {
  description = "리소스 태그"
  type        = map(string)
  default     = {}
}
