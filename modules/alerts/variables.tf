variable "name_prefix" {
  description = "Resource naming prefix."
  type        = string
}

variable "account_id" {
  description = "AWS account ID (or 000000000000 for local Floci)."
  type        = string
}

variable "enable_kms_encryption" {
  description = "Create a customer-managed KMS key permitting CloudWatch Alarms to publish encrypted SNS alerts."
  type        = bool
  default     = true
}

variable "alarm_email" {
  description = "Optional email address subscribed to the SNS alerts topic (leave empty to skip)."
  type        = string
  default     = ""
}
