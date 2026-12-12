# GitHub Actions OIDC 연동 + 최소 권한 역할 모듈
#
# 액세스 키를 GitHub Secrets에 저장하지 않는다.
# GitHub이 발급한 OIDC 토큰을 AWS STS가 검증하고, 1시간짜리 임시 자격 증명만 내준다.
#
# 역할 두 개로 나눈다.
# - plan  역할: PR에서 terraform plan 용. 읽기 전용.
# - apply 역할: main 브랜치의 production 환경(승인 필요)에서만. 정해진 리소스만 변경 가능.
#
# 이 모듈은 bootstrap(로컬 관리자)에서만 배포한다.
# apply 역할에는 IAM 변경 권한이 없으므로, CI가 자기 권한을 스스로 늘릴 수 없다.

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  partition  = data.aws_partition.current.partition
  account_id = data.aws_caller_identity.current.account_id
  repo       = "${var.github_owner}/${var.github_repo}"
  oidc_host  = "token.actions.githubusercontent.com"
  oidc_arn   = var.create_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : "arn:${local.partition}:iam::${local.account_id}:oidc-provider/${local.oidc_host}"
  trail_arn  = "arn:${local.partition}:cloudtrail:${var.aws_region}:${local.account_id}:trail/${var.trail_name}"
  managed_s3 = "arn:${local.partition}:s3:::${var.managed_bucket_prefix}*"
  state_obj  = "${var.state_bucket_arn}/${var.state_key_prefix}*"
  log_bucket = "arn:${local.partition}:s3:::${var.log_bucket_name}"

  # GitHub OIDC 토큰의 sub는 이름 뒤에 바뀌지 않는 숫자 ID를 붙인다.
  # 예: repo:wjyi0615@76645219/cloud-security-baseline@1493864261:ref:refs/heads/main
  # 이름이 같은 레포를 다시 만들어도 ID가 달라서 역할을 가로챌 수 없다.
  sub_repo = "repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}"
}

# 계정에 GitHub OIDC 공급자가 이미 있으면 create_oidc_provider = false
resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 1 : 0

  url            = "https://${local.oidc_host}"
  client_id_list = ["sts.amazonaws.com"]

  # AWS는 GitHub OIDC에 대해 자체 신뢰 루트로 검증하므로 지문 값은 실제로 쓰이지 않는다.
  # 일부 provider 버전 호환을 위해 공개된 값을 넣어둔다.
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
  ]

  tags = var.tags
}

# ---------------------------------------------------------------------------
# 신뢰 정책: 어떤 GitHub 워크플로가 이 역할을 쓸 수 있는가
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "plan_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # 이 레포의 PR, 그리고 main 브랜치의 배포 전 plan 단계에서만
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values = [
        "${local.sub_repo}:pull_request",
        "${local.sub_repo}:ref:refs/heads/main",
      ]
    }
  }
}

data "aws_iam_policy_document" "apply_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # 이 레포의 승인 절차가 걸린 GitHub Environment에서만
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["${local.sub_repo}:environment:${var.apply_environment}"]
    }
  }
}

# ---------------------------------------------------------------------------
# 권한 정책
# ---------------------------------------------------------------------------

# Trivy 예외 사유: s3:GetAccountPublicAccessBlock은 AWS가 리소스 지정을 지원하지 않아 "*"가 필수
#trivy:ignore:AVD-AWS-0057
data "aws_iam_policy_document" "plan" {
  statement {
    sid       = "ReadState"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = [local.state_obj]
  }

  statement {
    sid       = "ListStateBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [var.state_bucket_arn]
  }

  statement {
    sid    = "ReadManagedBuckets"
    effect = "Allow"
    actions = [
      "s3:GetBucketAcl",
      "s3:GetBucketCORS",
      "s3:GetBucketLocation",
      "s3:GetBucketLogging",
      "s3:GetBucketNotification",
      "s3:GetBucketObjectLockConfiguration",
      "s3:GetBucketOwnershipControls",
      "s3:GetBucketPolicy",
      "s3:GetBucketPolicyStatus",
      "s3:GetBucketPublicAccessBlock",
      "s3:GetBucketRequestPayment",
      "s3:GetBucketTagging",
      "s3:GetBucketVersioning",
      "s3:GetBucketWebsite",
      "s3:GetEncryptionConfiguration",
      "s3:GetLifecycleConfiguration",
      "s3:GetAccelerateConfiguration",
      "s3:GetReplicationConfiguration",
      "s3:GetAnalyticsConfiguration",
      "s3:GetIntelligentTieringConfiguration",
      "s3:GetInventoryConfiguration",
      "s3:GetMetricsConfiguration",
      "s3:ListBucket",
    ]
    resources = [local.managed_s3]
  }

  statement {
    sid       = "ReadTrail"
    effect    = "Allow"
    actions   = ["cloudtrail:DescribeTrails", "cloudtrail:GetTrail", "cloudtrail:GetTrailStatus", "cloudtrail:GetEventSelectors", "cloudtrail:ListTags"]
    resources = [local.trail_arn]
  }

  # 계정 단위 설정은 리소스를 지정할 수 없는 API (AWS 제약)
  statement {
    sid       = "ReadAccountPublicAccessBlock"
    effect    = "Allow"
    actions   = ["s3:GetAccountPublicAccessBlock"]
    resources = ["*"]
  }
}

# Trivy 예외 사유: s3:PutAccountPublicAccessBlock은 AWS가 리소스 지정을 지원하지 않아 "*"가 필수
#trivy:ignore:AVD-AWS-0057
data "aws_iam_policy_document" "apply" {
  source_policy_documents = [data.aws_iam_policy_document.plan.json]

  statement {
    sid       = "WriteState"
    effect    = "Allow"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = [local.state_obj]
  }

  statement {
    sid    = "ManageBuckets"
    effect = "Allow"
    actions = [
      "s3:CreateBucket",
      "s3:PutBucketOwnershipControls",
      "s3:PutBucketPolicy",
      "s3:PutBucketPublicAccessBlock",
      "s3:PutBucketTagging",
      "s3:PutBucketVersioning",
      "s3:PutEncryptionConfiguration",
      "s3:PutLifecycleConfiguration",
      "s3:DeleteBucketPolicy",
    ]
    resources = [local.managed_s3]
  }

  statement {
    sid       = "ManageTrail"
    effect    = "Allow"
    actions   = ["cloudtrail:CreateTrail", "cloudtrail:UpdateTrail", "cloudtrail:StartLogging", "cloudtrail:PutEventSelectors", "cloudtrail:AddTags", "cloudtrail:RemoveTags"]
    resources = [local.trail_arn]
  }

  # 계정 단위 설정은 리소스를 지정할 수 없는 API (AWS 제약)
  statement {
    sid       = "ManageAccountPublicAccessBlock"
    effect    = "Allow"
    actions   = ["s3:PutAccountPublicAccessBlock"]
    resources = ["*"]
  }

  # 감사 로그 보호: CI는 로그를 끄거나 지울 수 없다 (부인방지)
  statement {
    sid       = "ProtectAuditTrail"
    effect    = "Deny"
    actions   = ["cloudtrail:StopLogging", "cloudtrail:DeleteTrail"]
    resources = [local.trail_arn]
  }

  # 정책·수명 주기 설정은 처음 만들 때 CI가 써야 하므로 막지 않는다.
  # 대신 위험한 변경은 PR 보안 스캔과 production 승인 단계에서 걸러낸다.
  statement {
    sid       = "ProtectAuditLogs"
    effect    = "Deny"
    actions   = ["s3:DeleteBucket", "s3:DeleteObject", "s3:DeleteObjectVersion", "s3:DeleteBucketPolicy"]
    resources = [local.log_bucket, "${local.log_bucket}/*"]
  }
}

# ---------------------------------------------------------------------------
# 역할
# ---------------------------------------------------------------------------

resource "aws_iam_role" "plan" {
  name                 = "${var.name_prefix}-github-plan"
  description          = "GitHub Actions PR plan (read-only) for ${local.repo}"
  assume_role_policy   = data.aws_iam_policy_document.plan_trust.json
  max_session_duration = 3600
  tags                 = var.tags
}

resource "aws_iam_role_policy" "plan" {
  name   = "plan"
  role   = aws_iam_role.plan.id
  policy = data.aws_iam_policy_document.plan.json
}

resource "aws_iam_role" "apply" {
  name                 = "${var.name_prefix}-github-apply"
  description          = "GitHub Actions apply (production environment only) for ${local.repo}"
  assume_role_policy   = data.aws_iam_policy_document.apply_trust.json
  max_session_duration = 3600
  tags                 = var.tags
}

resource "aws_iam_role_policy" "apply" {
  name   = "apply"
  role   = aws_iam_role.apply.id
  policy = data.aws_iam_policy_document.apply.json
}
