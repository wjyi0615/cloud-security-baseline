output "trail_arn" {
  description = "CloudTrail ARN"
  value       = aws_cloudtrail.this.arn
}

output "log_bucket_id" {
  description = "로그 버킷 이름"
  value       = module.log_bucket.bucket_id
}

output "log_bucket_arn" {
  description = "로그 버킷 ARN"
  value       = module.log_bucket.bucket_arn
}
