mock_provider "google" {}

variables {
  gcp_project           = "test-project"
  recommender_bucket    = "test-artifacts"
  slack_secret_id       = "test-secret"
  notification_channels = ["projects/test-project/notificationChannels/1"]
}

run "project_scan" {
  command = plan
  assert {
    condition     = length(google_organization_iam_member.recommender_iam_members) == 0 && !contains(local.permissions, "roles/storage.objectCreator")
    error_message = "Project scans must have no organization grants or storage writes."
  }
  assert {
    condition     = google_cloudfunctions_function.recommender_checker_func.environment_variables["SLACK_WEBHOOK_SECRET_NAME"] == "projects/test-project/secrets/test-secret/versions/latest" && !contains(keys(google_cloudfunctions_function.recommender_checker_func.environment_variables), "SLACK_HOOK_URL")
    error_message = "Only a secret reference belongs in the runtime settings."
  }
}

run "organization_scan" {
  command = plan
  variables {
    scan_scope                        = "organization"
    organization_id                   = "123456789"
    idle_sql_recommender_enabled      = false
    rightsize_sql_recommender_enabled = false
  }
  assert {
    condition     = length(google_project_iam_member.recommender_project_iam_members) == 0 && !contains(local.permissions, "roles/recommender.cloudsqlViewer")
    error_message = "Disabled SQL scans must not receive SQL permissions."
  }
}
