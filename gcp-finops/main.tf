
# Recommander SA
resource "google_service_account" "recommender_service_account" {
  project      = var.gcp_project
  account_id   = "organization-checker"
  display_name = "SA For Organization Recommender"
  depends_on = [
    google_project_service.recommender_service
  ]
}

locals {
  compute_enabled = anytrue([
    var.idle_vm_recommender_enabled, var.idle_disk_recommender_enabled,
    var.idle_image_recommender_enabled, var.idle_ip_recommender_enabled,
    var.rightsize_vm_recommender_enabled, var.mig_rightsize_recommender_enabled
  ])
  permissions = toset(compact([
    "roles/cloudasset.viewer",
    local.compute_enabled ? "roles/recommender.computeViewer" : "",
    var.idle_sql_recommender_enabled || var.rightsize_sql_recommender_enabled ? "roles/recommender.cloudsqlViewer" : "",
    var.commitment_use_recommender_enabled ? "roles/recommender.ucsViewer" : "",
    var.billing_use_recommender_enabled ? "roles/recommender.projectCudViewer" : ""
  ]))
}

# IAM - Organization level (only if scan_scope is organization)
resource "google_organization_iam_member" "recommender_iam_members" {
  for_each = var.scan_scope == "organization" ? local.permissions : []
  org_id   = var.organization_id
  role     = each.value
  member   = "serviceAccount:${google_service_account.recommender_service_account.email}"
}

# IAM - Project level (only if scan_scope is project)
resource "google_project_iam_member" "recommender_project_iam_members" {
  for_each = var.scan_scope == "project" ? local.permissions : []
  project  = var.gcp_project
  role     = each.value
  member   = "serviceAccount:${google_service_account.recommender_service_account.email}"
}

resource "google_pubsub_topic" "recommender_checker_topic" {
  project = var.gcp_project
  name    = "organization-checker"
  depends_on = [
    google_project_service.recommender_service
  ]
}

data "archive_file" "recommender_checker_archive" {
  type = "zip"
  dynamic "source" {
    for_each = setunion(fileset("${path.module}/scripts/cloudfunctions/recommender-checker", "**/*.py"), toset(["requirements.txt"]))
    content {
      filename = source.value
      content  = file("${path.module}/scripts/cloudfunctions/recommender-checker/${source.value}")
    }
  }
  output_path = "${path.module}/scripts/cloudfunctions/recommender-checker.zip"
}

# GCS bucket

resource "google_storage_bucket" "org_recommender" {
  name                        = var.recommender_bucket
  location                    = var.bucket_location != "" ? var.bucket_location : var.gcp_region
  project                     = var.gcp_project
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }

  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      num_newer_versions = 5
    }
  }
}
resource "google_storage_bucket_object" "recommender_checker_object" {
  name   = "terraform/cloudfunctions/recommender-checker-${data.archive_file.recommender_checker_archive.output_sha256}.zip"
  bucket = google_storage_bucket.org_recommender.name
  source = data.archive_file.recommender_checker_archive.output_path
}

# Cloud Function
# Retire old state bindings without destroying the live webhook.
removed {
  from = google_secret_manager_secret_version.slack_webhook_version
  lifecycle {
    destroy = false
  }
}
removed {
  from = google_secret_manager_secret.slack_webhook
  lifecycle {
    destroy = false
  }
}
moved {
  from = google_secret_manager_secret_iam_member.function_secret_accessor[0]
  to   = google_secret_manager_secret_iam_member.function_secret_accessor
}

resource "google_secret_manager_secret_iam_member" "function_secret_accessor" {
  project   = var.gcp_project
  secret_id = var.slack_secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.recommender_service_account.email}"
}

# Cloud Function
resource "google_cloudfunctions_function" "recommender_checker_func" {
  project     = var.gcp_project
  region      = var.gcp_region
  name        = "org-checker"
  description = "check recommendation within GCP Org"
  runtime     = "python312"

  available_memory_mb   = 512
  source_archive_bucket = google_storage_bucket.org_recommender.name
  source_archive_object = google_storage_bucket_object.recommender_checker_object.name
  timeout               = 300
  entry_point           = "check_recommender"

  event_trigger {
    event_type = "google.pubsub.topic.publish"
    resource   = google_pubsub_topic.recommender_checker_topic.name
    failure_policy {
      retry = false
    }
  }

  environment_variables = {
    GCP_PROJECT                        = var.gcp_project
    SCAN_SCOPE                         = var.scan_scope
    ORGANIZATION_ID                    = var.organization_id
    MIN_COST_THRESHOLD                 = var.min_cost_threshold
    SLACK_WEBHOOK_SECRET_NAME          = "projects/${var.gcp_project}/secrets/${var.slack_secret_id}/versions/latest"
    IDLE_VM_RECOMMENDER_ENABLED        = var.idle_vm_recommender_enabled
    IDLE_SQL_RECOMMENDER_ENABLED       = var.idle_sql_recommender_enabled
    IDLE_DISK_RECOMMENDER_ENABLED      = var.idle_disk_recommender_enabled
    IDLE_IMAGE_RECOMMENDER_ENABLED     = var.idle_image_recommender_enabled
    IDLE_IP_RECOMMENDER_ENABLED        = var.idle_ip_recommender_enabled
    RIGHTSIZE_VM_RECOMMENDER_ENABLED   = var.rightsize_vm_recommender_enabled
    RIGHTSIZE_SQL_RECOMMENDER_ENABLED  = var.rightsize_sql_recommender_enabled
    MIG_RIGHTSIZE_RECOMMENDER_ENABLED  = var.mig_rightsize_recommender_enabled
    COMMITMENT_USE_RECOMMENDER_ENABLED = var.commitment_use_recommender_enabled
    BILLING_USE_RECOMMENDER_ENABLED    = var.billing_use_recommender_enabled
  }
  depends_on = [google_secret_manager_secret_iam_member.function_secret_accessor]
  lifecycle {
    precondition {
      condition     = var.scan_scope != "organization" || can(regex("^[0-9]+$", var.organization_id))
      error_message = "Organization scanning requires an organization ID."
    }
  }
  service_account_email = google_service_account.recommender_service_account.email
}

# Scheduler
resource "google_cloud_scheduler_job" "recommender_checker_scheduler" {
  project     = var.gcp_project
  region      = var.gcp_region
  name        = "org-checker-scheduler"
  description = "check Recommender for all GCP projects"
  schedule    = var.job_schedule
  time_zone   = var.job_timezone

  pubsub_target {
    topic_name = google_pubsub_topic.recommender_checker_topic.id
    data       = base64encode("{}")
  }
  retry_config {
    max_backoff_duration = "3600s"
    max_doublings        = 5
    max_retry_duration   = "30s"
    min_backoff_duration = "5s"
    retry_count          = 3
  }
}
