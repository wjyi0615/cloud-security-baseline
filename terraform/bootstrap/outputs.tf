output "state_bucket" {
  description = "envs/dev의 backend.hcl에 넣을 state 버킷 이름"
  value       = module.state_bucket.bucket_id
}

output "plan_role_arn" {
  description = "GitHub 레포 Settings > Variables > AWS_PLAN_ROLE_ARN"
  value       = module.github_oidc.plan_role_arn
}

output "apply_role_arn" {
  description = "GitHub 레포 Settings > Variables > AWS_APPLY_ROLE_ARN"
  value       = module.github_oidc.apply_role_arn
}
