variable "name_prefix" {
  description = "Resource naming prefix."
  type        = string
}

variable "aws_region" {
  description = "AWS region used in scoped CloudWatch Log Group IAM ARNs."
  type        = string
}

variable "account_id" {
  description = "Optional AWS account ID override (used for local Floci). Empty triggers sts:GetCallerIdentity."
  type        = string
  default     = ""
}

variable "app_bucket_name" {
  description = "S3 bucket name the EC2 application role may read/write."
  type        = string
}

variable "log_group_name" {
  description = "CloudWatch log group name the EC2 application role may stream to."
  type        = string
}

variable "attach_managed_ssm_policy" {
  description = "Attach AmazonSSMManagedInstanceCore for SSH-free Session Manager access."
  type        = bool
  default     = true
}

variable "enable_github_oidc" {
  description = "Create the GitHub Actions OIDC deploy role using the account-wide OIDC provider from bootstrap/ (disable for local Floci)."
  type        = bool
  default     = true
}

variable "github_oidc_subjects" {
  description = "Exact OIDC sub claims allowed to assume the GitHub Actions role (required when enable_github_oidc is true)."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for s in var.github_oidc_subjects :
      can(regex("^repo:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+:.+$", s)) && !can(regex("\\*", s))
    ])
    error_message = "Each github_oidc_subjects entry must be an exact repo:<owner>/<repo>:<claim> claim without wildcards."
  }
}

variable "state_bucket_name" {
  description = "Optional Terraform remote state S3 bucket name to scope CI/CD state access."
  type        = string
  default     = ""
}

variable "enable_rds_secret_access" {
  description = "Grant the EC2 instance role read access to the RDS Secrets Manager secret."
  type        = bool
  default     = false
}

variable "db_secret_arn" {
  description = "Secrets Manager ARN for the RDS master user password (used when enable_rds_secret_access is true)."
  type        = string
  default     = ""
}

variable "enable_rds_iam_auth" {
  description = "Grant the EC2 instance role rds-db:connect permission scoped to the RDS resource ID."
  type        = bool
  default     = false
}

variable "db_resource_id" {
  description = "RDS DbiResourceId used to scope rds-db:connect permissions."
  type        = string
  default     = ""
}

variable "db_username" {
  description = "Database username allowed for IAM database authentication."
  type        = string
  default     = "appadmin"
}
