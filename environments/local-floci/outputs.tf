output "vpc_id" {
  description = "Provisioned VPC ID."
  value       = module.vpc.vpc_id
}

output "app_instance_id" {
  description = "EC2 instance ID."
  value       = module.compute.instance_id
}

output "app_bucket_name" {
  description = "Application assets S3 bucket."
  value       = module.assets_bucket.bucket_name
}

output "db_endpoint" {
  description = "RDS PostgreSQL endpoint."
  value       = module.rds.db_endpoint
}
