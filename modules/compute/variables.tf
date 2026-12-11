variable "name_prefix" {
  description = "Resource naming prefix."
  type        = string
}

variable "environment" {
  description = "Deployment environment name (e.g. local-floci, staging, prod)."
  type        = string
}

variable "ami_id" {
  description = "Optional explicit AMI ID. Leave empty on AWS to query latest Amazon Linux 2023."
  type        = string
  default     = ""
}

variable "instance_type" {
  description = "EC2 instance type (t3.micro / t2.micro for AWS Free Tier)."
  type        = string
  default     = "t3.micro"
}

variable "enable_asg" {
  description = "Provision a Multi-AZ Auto Scaling Group + Launch Template instead of a single EC2 instance."
  type        = bool
  default     = false
}

variable "subnet_ids" {
  description = "Subnet IDs (first subnet used for standalone EC2; >= 2 AZ subnets required when enable_asg is true)."
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 1
    error_message = "Provide at least one subnet ID."
  }
}

variable "target_group_arns" {
  description = "Optional ALB target group ARNs to register ASG instances with."
  type        = list(string)
  default     = []
}

variable "asg_capacity" {
  description = "Min, desired, and max instance counts for the Auto Scaling Group."
  type = object({
    min     = number
    desired = number
    max     = number
  })
  default = {
    min     = 2
    desired = 2
    max     = 4
  }
}

variable "associate_public_ip" {
  description = "Associate a public IPv4 address (true in staging without NAT, false behind ALB/NAT)."
  type        = bool
  default     = true
}

variable "app_security_group_id" {
  description = "Security group ID attached to the EC2 instance."
  type        = string
}

variable "iam_instance_profile_name" {
  description = "IAM instance profile name attached to the EC2 instance."
  type        = string
}

variable "log_group_name" {
  description = "CloudWatch Log Group name for application logs."
  type        = string
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days."
  type        = number
  default     = 14
}

variable "enable_detailed_monitoring" {
  description = "Enable 1-minute CloudWatch detailed EC2 monitoring (paid feature on AWS)."
  type        = bool
  default     = false
}

variable "alarm_actions" {
  description = "List of SNS topic ARNs notified when compute alarms fire or recover."
  type        = list(string)
  default     = []
}

variable "enable_cloudwatch_agent" {
  description = "Install and start Amazon CloudWatch Agent to ship Nginx logs to CloudWatch Logs."
  type        = bool
  default     = true
}
