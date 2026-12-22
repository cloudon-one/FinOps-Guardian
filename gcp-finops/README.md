# GCP recommendation scans

Cloud Scheduler publishes to Pub/Sub every eight hours by default. A Python 3.12 function queries Cloud Asset Inventory and the Recommender API and sends recommendations to Slack. Project scope is the default. Review the [recommender list](../README.md#supported-recommenders) and disable unneeded categories in variables.tf inputs.

## State and secrets migration

1. Pause the scheduler. Record the current backend location and secure a state backup. For existing deployments use the **same bucket and prefix** on the first initialization. Never initialize against an empty replacement state by accident. For new environments provision a dedicated versioned GCS backend with uniform access, public access prevention, audit logs, retention and tightly scoped administrators. Use a distinct prefix per environment. Keep the function source bucket separate.
2. Supply backend settings via a private file containing bucket and prefix. Run `tofu init -backend-config=production.tfbackend`. Review the existing state addresses. Use an approved, backed-up state migration for intentional moves.
3. Provision a Slack incoming webhook version outside OpenTofu in Secret Manager in the deployment project. Store only its ID in OpenTofu. Existing managed secrets and versions are detached with destroy disabled. Verify the plan contains no secret deletion. Restrict historical state versions, plans and CI logs. Rotate previously configured webhooks and revoke old URLs after checking delivery. The runtime reads the latest version and accepts only HTTPS hooks.slack.com/services/ destinations.
4. Supply a verified Cloud Monitoring notification channel independent of Slack. Review IAM in staging, including organization inheritance and permissions for each enabled recommendation type. The runtime account has no source bucket writer role. The deployer and build service still need their own deployment permissions.

## Example inputs

```hcl
gcp_project           = "your-project"
gcp_region            = "europe-west1"
recommender_bucket    = "your-unique-function-source-bucket"
slack_secret_id       = "slack-webhook-url"
notification_channels = ["projects/your-project/notificationChannels/123456789"]
scan_scope            = "project"
min_cost_threshold    = 0
```

For organization scans, set scan_scope to organization and supply a numeric organization_id. Confirm that the broader scope is authorized. The minimum cost threshold is an absolute monetary value in each recommendation's currency.

Run `tofu plan` with the reviewed inputs. Check the versioned source object, Secret Manager grant and monitoring policy. After approved staging deployment, test an enabled recommendation, secret rotation and a failed delivery. Confirm the independent alert before resuming the schedule. Failed recommenders fail the invocation after the other initialized checks run. Slack delivery retries selected transient responses at most twice. Timeouts may represent successful delivery and are not retried automatically.

For rollback, pause the scheduler, select an approved prior source revision with secret-reference support, and reconcile state before redeployment. Never restore plaintext webhook settings.
