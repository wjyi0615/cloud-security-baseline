# bootstrap: 로컬 관리자 자격 증명으로 "처음 한 번"만 배포한다.
#
# 만드는 것
# 1. Terraform state 버킷 (envs/dev가 사용)
# 2. GitHub OIDC 공급자 + plan/apply 역할
#
# 권한을 주는 리소스(IAM)는 여기서만 관리한다.
# CI의 apply 역할에는 IAM 권한이 없으므로, 권한을 바꾸려면 사람이 로컬에서 이 디렉터리를 apply해야 한다.

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }

  # bootstrap state는 로컬에 둔다 (state 버킷을 여기서 만들기 때문).
  # terraform.tfstate는 .gitignore에 포함되어 있으니 안전한 곳에 따로 보관할 것.
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.tags
  }
}

data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  # envs/dev/main.tf의 이름 규칙과 반드시 같아야 한다
  state_bucket_name = "${var.name_prefix}-${local.account_id}-tfstate"
  dev_bucket_prefix = "${var.name_prefix}-${local.account_id}-dev-"
  dev_log_bucket    = "${local.dev_bucket_prefix}cloudtrail"
  dev_trail_name    = "${var.name_prefix}-dev-trail"

  tags = {
    Project   = "cloud-security-baseline"
    ManagedBy = "terraform"
    Stack     = "bootstrap"
  }
}

module "state_bucket" {
  source = "../modules/s3"

  bucket_name                        = local.state_bucket_name
  force_destroy                      = false
  noncurrent_version_expiration_days = 90
}

module "github_oidc" {
  source = "../modules/iam"

  github_owner          = var.github_owner
  github_repo           = var.github_repo
  github_owner_id       = var.github_owner_id
  github_repo_id        = var.github_repo_id
  apply_environment     = "production"
  create_oidc_provider  = var.create_oidc_provider
  name_prefix           = var.name_prefix
  aws_region            = var.aws_region
  trail_name            = local.dev_trail_name
  state_bucket_arn      = module.state_bucket.bucket_arn
  state_key_prefix      = "envs/"
  managed_bucket_prefix = local.dev_bucket_prefix
  log_bucket_name       = local.dev_log_bucket
}
