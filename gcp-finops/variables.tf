variable "organization_id" {
  type        = string
  default     = ""
  description = "OPTIONAL: GCP Organization ID (required for organization-level scanning)"
}

variable "scan_scope" {
  type        = string
  default     = "project"
  description = "OPTIONAL: Scan scope - 'organization' or 'project' (default: project)"
  validation {
    condition     = contains(["organization", "project"], var.scan_scope)
    error_message = "scan_scope must be either 'organization' or 'project'"
  }
}

variable "gcp_project" {
  type        = string
  description = "REQUIRED: GCP Project ID to deploy the Cloud Function"
}

variable "gcp_region" {
  type        = string
  default     = "europe-west1"
  description = "OPTIONAL: GCP Region to deploy"
}

variable "bucket_location" {
  type        = string
  default     = ""
  description = "OPTIONAL: GCS bucket location. Defaults to gcp_region if not set."
}

variable "recommender_bucket" {
  type        = string
  description = "REQUIRED: GCS bucket to manage Cloud Function codes"
}

variable "slack_secret_id" {
  type        = string
  description = "Existing Secret Manager secret ID in gcp_project. Provision its value outside OpenTofu."
  validation {
    condition     = can(regex("^[a-zA-Z0-9_-]{1,255}$", var.slack_secret_id))
    error_message = "Provide a secret ID only."
  }
}

variable "job_schedule" {
  type        = string
  default     = "0 */8 * * *"
  description = "OPTIONAL: a cron expression for periodic execution"
}

variable "job_timezone" {
  type        = string
  default     = "Etc/GMT"
  description = "OPTIONAL: timezone"
}

variable "idle_vm_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable Idle VM Recommender"
}

variable "idle_disk_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable Idle Disk Recommender"
}

variable "idle_image_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable Idle Image Recommender"
}

variable "idle_ip_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable Idle IP Recommender"
}

variable "idle_sql_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable Idle SQL Recommender"
}

variable "rightsize_vm_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable right sized VM Recommender"
}

variable "rightsize_sql_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable right sized SQL Recommender"
}

variable "commitment_use_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable Commitment use Recommender"
}

variable "billing_use_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable Billing use Recommender"
}

variable "mig_rightsize_recommender_enabled" {
  type        = bool
  default     = true
  description = "OPTIONAL: Option to enable MIG machine type right-sizing Recommender"
}

variable "min_cost_threshold" {
  type        = number
  default     = 0
  description = "OPTIONAL: Minimum cost threshold for recommendations (skip recommendations below this value)"
}

variable "notification_channels" {
  type        = list(string)
  description = "Existing Cloud Monitoring notification channel resource names."
  validation {
    condition     = length(var.notification_channels) > 0 && alltrue([for channel in var.notification_channels : can(regex("^projects/[^/]+/notificationChannels/[0-9]+$", channel))])
    error_message = "Supply at least one Monitoring notification channel."
  }
}
