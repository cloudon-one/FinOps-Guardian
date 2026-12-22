mock_provider "aws" {
  mock_resource "aws_dynamodb_table" {
    defaults = { arn = "arn:aws:dynamodb:us-east-1:123456789012:table/test" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:123456789012:log-group:test" }
  }
  mock_resource "aws_scheduler_schedule_group" {
    defaults = { arn = "arn:aws:scheduler:us-east-1:123456789012:schedule-group/test" }
  }
  mock_resource "aws_sqs_queue" {
    defaults = { arn = "arn:aws:sqs:us-east-1:123456789012:test" }
  }
  mock_resource "aws_lambda_alias" {
    defaults = { arn = "arn:aws:lambda:us-east-1:123456789012:function:test:scheduled" }
  }
  mock_resource "aws_lambda_function" {
    defaults = { arn = "arn:aws:lambda:us-east-1:123456789012:function:test", version = "1" }
  }
  mock_resource "aws_iam_policy" {
    defaults = { arn = "arn:aws:iam::123456789012:policy/test" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/test" }
  }
}
mock_provider "aws" {
  alias = "ses"
  mock_resource "aws_ses_email_identity" {
    defaults = { arn = "arn:aws:ses:us-east-1:123456789012:identity/sender@example.org" }
  }
}
variables {
  email_identity = "sender@example.org"
  to_address     = "owner@example.org"
  sns_topic_arn  = "arn:aws:sns:us-east-1:123456789012:alarms"
}
run "reject_live_mode" {
  command = plan
  variables {
    dry_run = false
  }
  expect_failures = [var.dry_run]
}

run "safe_defaults" {
  command = plan
  assert {
    condition     = aws_lambda_function.inventory.environment[0].variables["KEEP_TAG_KEY"] == "auto-deletion" && aws_lambda_function.inventory.environment[0].variables["KEEP_TAG_VALUE"] == "skip-resource" && aws_lambda_function.inventory.environment[0].variables["DRY_RUN"] == "true"
    error_message = "Protection tags and inventory-only mode must reach Lambda."
  }
  assert {
    condition     = aws_scheduler_schedule.inventory.state == "DISABLED" && aws_lambda_function.inventory.reserved_concurrent_executions == 1 && aws_lambda_function_event_invoke_config.scheduled.maximum_retry_attempts == 0
    error_message = "Inventory must require opt-in and prevent overlapping scans."
  }
}
