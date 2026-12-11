variable "floci_endpoint" {
  description = "Local Floci endpoint URL."
  type        = string
  default     = "http://localhost:4566"
}

variable "db_password" {
  description = "Ephemeral write-only PostgreSQL master password (set via TF_VAR_db_password)."
  type        = string
  sensitive   = true
  ephemeral   = true
}
