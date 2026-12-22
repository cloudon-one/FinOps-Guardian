variable "aws_region" {
  type        = string
  description = "AWS Region to deploy all resources"
  default     = "us-east-1"
}

variable "assume_role_arn" {
  description = "ARN of the IAM Role to assume in the member account"
  type        = string
  default     = null
}

variable "default_tags" {
  type        = map(string)
  description = "Tags to apply across all resources handled by this provider"
  default = {
    ManagedBy = "OpenTofu"
  }
}

variable "environment" {
  type        = string
  description = "Environment name for resource tagging"
  default     = "production"
}

variable "function_name" {
  type        = string
  description = "Name of the Lambda function"
  default     = "NightlyClean"
  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,54}$", var.function_name))
    error_message = "Use up to 54 letters, digits, hyphens or underscores to leave room for role suffixes."
  }
}

variable "function_description" {
  type        = string
  description = "Description of the Lambda function"
  default     = "AWS inventory and owner review report"
}

variable "function_timeout" {
  type        = number
  description = "The amount of time your Lambda Function has to run in seconds"
  default     = 300
  validation {
    condition     = var.function_timeout >= 60 && var.function_timeout <= 900 && floor(var.function_timeout) == var.function_timeout
    error_message = "Use an integer timeout from 60 through 900 seconds."
  }
}

variable "dry_run" {
  type        = bool
  description = "Inventory only. Live resource changes are disabled."
  default     = true
  validation {
    condition     = var.dry_run == true
    error_message = "Live cleanup is disabled."
  }
}

variable "check_all_regions" {
  type        = bool
  description = "Whether to check for resources in all regions or just specific ones (default: false = specific)"
  default     = false
}

variable "keep_tag_key" {
  type        = map(string)
  description = "Key of the tag to configure as resources to keep"
  validation {
    condition     = length(var.keep_tag_key) == 1 && alltrue([for k, v in var.keep_tag_key : trimspace(k) != "" && trimspace(v) != ""])
    error_message = "Provide exactly one nonempty protection tag."
  }
  default = {
    "auto-deletion" = "skip-resource"
  }
}

variable "event_cron" {
  type        = string
  description = "Cron expression for EventBridge Scheduler in UTC"
  default     = "cron(0 23 * * ? *)"
}

variable "inventory_regions" {
  type        = list(string)
  default     = []
  description = "Regions to inventory. Defaults to the deployment region."
}

variable "email_identity" {
  type        = string
  sensitive   = true
  description = "Email identity to send mail"
}

variable "to_address" {
  type        = string
  sensitive   = true
  description = "Recipient email address"
}

variable "ses_region" {
  type        = string
  description = "AWS region where SES identities are verified"
  default     = "us-east-1"
}

variable "sns_topic_arn" {
  type = string
  validation {
    condition     = can(regex("^arn:[^:]+:sns:[^:]+:[0-9]{12}:.+$", var.sns_topic_arn))
    error_message = "Supply an SNS topic ARN."
  }
  description = "SNS topic ARN for CloudWatch alarms."
}

variable "schedule_enabled" {
  type        = bool
  default     = false
  description = "Enable Scheduler after the deployment and delivery checks pass."
}
