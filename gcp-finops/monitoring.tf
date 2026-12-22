resource "google_monitoring_alert_policy" "failed_scans" {
  project               = var.gcp_project
  display_name          = "FinOps recommendation scan failures"
  combiner              = "OR"
  notification_channels = var.notification_channels
  depends_on            = [google_project_service.recommender_service]

  conditions {
    display_name = "Unsuccessful function execution"
    condition_threshold {
      filter          = "resource.type = \"cloud_function\" AND resource.labels.function_name = \"${google_cloudfunctions_function.recommender_checker_func.name}\" AND resource.labels.region = \"${var.gcp_region}\" AND metric.type = \"cloudfunctions.googleapis.com/function/execution_count\" AND metric.labels.status != \"ok\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"
      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_SUM"
      }
    }
  }
}
