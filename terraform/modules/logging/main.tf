# 감사 로그 모듈
# - 모든 리전의 관리 이벤트를 기록하는 CloudTrail
# - 로그 파일 무결성 검증 (변조 탐지)
# - 로그 전용 S3 버킷 (s3 모듈 재사용)

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  trail_arn  = "arn:${data.aws_partition.current.partition}:cloudtrail:${data.aws_region.current.name}:${local.account_id}:trail/${var.trail_name}"
  log_prefix = "cloudtrail"
}

# CloudTrail 서비스만, 이 계정의 이 트레일에서만 쓸 수 있게 제한한다 (confused deputy 방지)
data "aws_iam_policy_document" "cloudtrail_write" {
  statement {
    sid       = "AWSCloudTrailAclCheck"
    effect    = "Allow"
    actions   = ["s3:GetBucketAcl"]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::${var.log_bucket_name}"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid       = "AWSCloudTrailWrite"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["arn:${data.aws_partition.current.partition}:s3:::${var.log_bucket_name}/${local.log_prefix}/AWSLogs/${local.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }
}

module "log_bucket" {
  source = "../s3"

  bucket_name                        = var.log_bucket_name
  force_destroy                      = false
  expiration_days                    = var.log_retention_days
  noncurrent_version_expiration_days = 30
  additional_policy_json             = data.aws_iam_policy_document.cloudtrail_write.json
  tags                               = var.tags
}

resource "aws_cloudtrail" "this" {
  #checkov:skip=CKV_AWS_35:KMS 고객 관리형 키는 월 과금이 있어 SSE-S3로 대체 (docs/architecture.md 참고)
  #checkov:skip=CKV_AWS_252:SNS 알림은 확장 단계에서 추가 예정
  #checkov:skip=CKV2_AWS_10:CloudWatch Logs 연동은 수집 비용이 있어 확장 단계로 분리
  name                          = var.trail_name
  s3_bucket_name                = module.log_bucket.bucket_id
  s3_key_prefix                 = local.log_prefix
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true
  enable_logging                = true

  event_selector {
    read_write_type           = "All"
    include_management_events = true
  }

  tags = var.tags

  depends_on = [module.log_bucket]
}
