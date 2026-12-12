# 보안 기본값이 적용된 S3 버킷 모듈
# - 퍼블릭 액세스 4종 차단
# - 기본 암호화 (SSE-S3, AES256)
# - 버저닝
# - ACL 비활성화 (BucketOwnerEnforced)
# - TLS(HTTPS) 이외 요청 거부

resource "aws_s3_bucket" "this" {
  #checkov:skip=CKV_AWS_144:교차 리전 복제는 비용 대비 효과가 낮아 dev 기본선에서는 제외 (docs/architecture.md 참고)
  #checkov:skip=CKV_AWS_145:KMS 고객 관리형 키는 월 과금이 있어 SSE-S3로 대체 (docs/architecture.md 참고)
  #checkov:skip=CKV2_AWS_62:이벤트 알림은 이 기본선의 범위가 아님
  #checkov:skip=CKV_AWS_18:접근 로그 버킷 자체에 다시 접근 로그를 걸면 순환이 생기므로 호출 측에서 판단
  bucket        = var.bucket_name
  force_destroy = var.force_destroy

  tags = var.tags
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    id     = "expire-and-cleanup"
    status = "Enabled"

    filter {}

    dynamic "expiration" {
      for_each = var.expiration_days == null ? [] : [var.expiration_days]
      content {
        days = expiration.value
      }
    }

    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_expiration_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.this]
}

# TLS 강제 + 호출 측에서 넘긴 추가 정책 문장을 하나의 버킷 정책으로 합친다
data "aws_iam_policy_document" "this" {
  source_policy_documents = var.additional_policy_json == null ? [] : [var.additional_policy_json]

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    resources = [
      aws_s3_bucket.this.arn,
      "${aws_s3_bucket.this.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_bucket.this.id
  policy = data.aws_iam_policy_document.this.json

  # 퍼블릭 차단이 먼저 적용된 뒤에 정책을 붙인다
  depends_on = [aws_s3_bucket_public_access_block.this]
}
