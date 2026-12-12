output "plan_role_arn" {
  description = "PR plan용 역할 ARN → GitHub 레포 Variables의 AWS_PLAN_ROLE_ARN"
  value       = aws_iam_role.plan.arn
}

output "apply_role_arn" {
  description = "배포용 역할 ARN → GitHub 레포 Variables의 AWS_APPLY_ROLE_ARN"
  value       = aws_iam_role.apply.arn
}
