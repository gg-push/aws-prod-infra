variable "bucket_name" {
  description = "Globally unique S3 bucket name."
  type        = string
}

variable "force_destroy" {
  description = "Allow Terraform to destroy a non-empty bucket."
  type        = bool
  default     = false
}

variable "noncurrent_version_expiration_days" {
  description = "Days after which noncurrent S3 object versions expire."
  type        = number
  default     = 90
}

variable "lifecycle_rule_id" {
  description = "Identifier for the noncurrent version expiration lifecycle rule."
  type        = string
  default     = "expire-noncurrent-versions"
}
