output "trail_arn" {
  description = "CloudTrail ARN"
  value       = module.audit_logging.trail_arn
}

output "log_bucket" {
  description = "감사 로그 버킷"
  value       = module.audit_logging.log_bucket_id
}

output "artifacts_bucket" {
  description = "예시 애플리케이션 버킷"
  value       = module.artifacts_bucket.bucket_id
}
