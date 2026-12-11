variable "name_prefix" {
  description = "Resource naming prefix."
  type        = string
}

variable "aws_region" {
  description = "AWS region used in scoped CloudWatch, SNS, and RDS IAM ARNs."
  type        = string
}

variable "account_id" {
  description = "Optional AWS account ID override. Empty triggers sts:GetCallerIdentity."
  type        = string
  default     = ""
}

variable "ec2_role_arn" {
  description = "ARN of the EC2 application IAM role that CI/CD is permitted to pass to EC2."
  type        = string
}

variable "app_bucket_name" {
  description = "Application assets S3 bucket name that CI/CD is permitted to manage."
  type        = string
}

variable "log_group_name" {
  description = "CloudWatch log group name that CI/CD is permitted to manage."
  type        = string
}

variable "state_bucket_name" {
  description = "Optional Terraform remote state S3 bucket name to scope CI/CD state access."
  type        = string
  default     = ""
}

variable "github_oidc_subjects" {
  description = "Exact OIDC sub claims allowed to assume the GitHub Actions role."
  type        = list(string)

  validation {
    condition = length(var.github_oidc_subjects) > 0 && alltrue([
      for s in var.github_oidc_subjects :
      can(regex("^repo:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+:.+$", s)) && !can(regex("\\*", s))
    ])
    error_message = "Each github_oidc_subjects entry must be an exact repo:<owner>/<repo>:<claim> claim without wildcards."
  }
}
