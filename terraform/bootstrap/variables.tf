variable "aws_region" {
  description = "배포 리전"
  type        = string
  default     = "ap-southeast-2"
}

variable "name_prefix" {
  description = "모든 리소스 이름 접두사"
  type        = string
  default     = "csb"
}

variable "github_owner" {
  description = "GitHub 사용자 또는 조직 이름"
  type        = string
  default     = "wjyi0615"
}

variable "github_repo" {
  description = "GitHub 레포 이름"
  type        = string
  default     = "cloud-security-baseline"
}

variable "github_owner_id" {
  description = "GitHub 사용자의 숫자 ID (https://api.github.com/users/<이름> 의 id)"
  type        = string
  default     = "76645219"
}

variable "github_repo_id" {
  description = "GitHub 레포의 숫자 ID (https://api.github.com/repos/<소유자>/<레포> 의 id)"
  type        = string
  default     = "1493864261"
}

variable "create_oidc_provider" {
  description = "계정에 GitHub OIDC 공급자가 이미 있으면 false"
  type        = bool
  default     = true
}
