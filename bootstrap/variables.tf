variable "aws_region" {
  description = "AWS region for the Terraform remote state bucket."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project tag applied to bootstrap resources."
  type        = string
  default     = "aws-prod-infra"
}

variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for Terraform remote state."
  type        = string
}

variable "force_destroy" {
  description = "Allow destroying a non-empty state bucket (keep false in production)."
  type        = bool
  default     = false
}

variable "create_github_oidc_provider" {
  description = "Create the account-wide GitHub Actions OIDC identity provider."
  type        = bool
  default     = true
}

variable "budget_alert_email" {
  description = "Optional email address for account-wide AWS Budgets Free-Tier spend alerts (leave empty to skip)."
  type        = string
  default     = ""
}

variable "monthly_budget_limit_usd" {
  description = "Monthly AWS cost budget limit in USD when budget_alert_email is set."
  type        = string
  default     = "5"
}
