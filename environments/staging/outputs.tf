output "vpc_id" {
  description = "Staging VPC ID."
  value       = module.vpc.vpc_id
}

output "app_instance_id" {
  description = "Staging EC2 instance ID (used as SSM Session Manager bastion target)."
  value       = module.compute.instance_id
}

output "app_public_ip" {
  description = "Public IPv4 of the staging EC2 instance."
  value       = module.compute.instance_public_ip
}

output "app_bucket_name" {
  description = "Staging S3 assets bucket."
  value       = module.assets_bucket.bucket_name
}

output "db_endpoint" {
  description = "Private RDS PostgreSQL endpoint."
  value       = module.rds.db_endpoint
}

output "db_address" {
  description = "Private RDS PostgreSQL hostname."
  value       = module.rds.db_address
}

output "ssm_rds_tunnel_command" {
  description = "AWS CLI command to open a zero-SSH SSM port-forwarding tunnel to private RDS on localhost:5432."
  value       = "aws ssm start-session --region ${var.aws_region} --target ${module.compute.instance_id} --document-name AWS-StartPortForwardingSessionToRemoteHost --parameters '{\"host\":[\"${module.rds.db_address}\"],\"portNumber\":[\"5432\"],\"localPortNumber\":[\"5432\"]}'"
}

output "github_actions_role_arn" {
  description = "OIDC IAM role ARN for GitHub Actions."
  value       = var.enable_github_oidc ? module.github_oidc[0].role_arn : null
}

output "alerts_topic_arn" {
  description = "SNS alerts topic ARN for CloudWatch alarms."
  value       = module.alerts.topic_arn
}
