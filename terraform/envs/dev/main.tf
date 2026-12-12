# dev 환경: GitHub Actions(apply 역할)가 배포한다.
#
# 만드는 것
# 1. 계정 단위 S3 퍼블릭 액세스 차단
# 2. CloudTrail 감사 로그 + 로그 전용 버킷
# 3. 예시 애플리케이션 버킷 (s3 모듈 재사용 예시)

terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }

  # bucket은 실행 시 -backend-config로 넘긴다 (backend.hcl.example 참고)
  backend "s3" {
    key          = "envs/dev/terraform.tfstate"
    region       = "ap-southeast-2"
    encrypt      = true
    use_lockfile = true
  }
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

  # bootstrap/main.tf의 이름 규칙과 반드시 같아야 한다 (apply 역할 권한이 이 이름에 묶여 있음)
  bucket_prefix  = "${var.name_prefix}-${local.account_id}-dev-"
  log_bucket     = "${local.bucket_prefix}cloudtrail"
  trail_name     = "${var.name_prefix}-dev-trail"
  artifacts_name = "${local.bucket_prefix}artifacts"

  tags = {
    Project     = "cloud-security-baseline"
    Environment = "dev"
    ManagedBy   = "terraform"
  }
}

# 계정 전체에서 S3 퍼블릭 공개를 차단한다.
# 버킷 단위 설정을 실수로 풀어도 계정 단위에서 한 번 더 막힌다 (심층 방어).
resource "aws_s3_account_public_access_block" "this" {
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

module "audit_logging" {
  source = "../../modules/logging"

  trail_name         = local.trail_name
  log_bucket_name    = local.log_bucket
  log_retention_days = var.log_retention_days
}

module "artifacts_bucket" {
  source = "../../modules/s3"

  bucket_name     = local.artifacts_name
  force_destroy   = true
  expiration_days = 90
}
