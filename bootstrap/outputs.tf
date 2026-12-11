output "state_bucket_name" {
  description = "Name of the S3 bucket storing Terraform state."
  value       = module.state_bucket.bucket_name
}

output "state_bucket_arn" {
  description = "ARN of the S3 bucket storing Terraform state."
  value       = module.state_bucket.bucket_arn
}

output "github_oidc_provider_arn" {
  description = "ARN of the account-wide GitHub Actions OIDC provider when created, else null."
  value       = var.create_github_oidc_provider ? aws_iam_openid_connect_provider.github[0].arn : null
}

output "budget_name" {
  description = "Name of the account-wide AWS monthly cost budget when configured, else null."
  value       = var.budget_alert_email != "" ? aws_budgets_budget.monthly_cost[0].name : null
}
