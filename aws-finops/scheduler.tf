data "aws_caller_identity" "current" {}

resource "aws_scheduler_schedule_group" "inventory" {
  name = "${var.function_name}-inventory"
}

resource "aws_iam_role" "scheduler" {
  name = "${var.function_name}-scheduler"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "scheduler.amazonaws.com" }
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
        ArnEquals    = { "aws:SourceArn" = aws_scheduler_schedule_group.inventory.arn }
      }
    }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  role = aws_iam_role.scheduler.id
  name = "inventory-delivery"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = "lambda:InvokeFunction", Resource = aws_lambda_alias.scheduled.arn },
      { Effect = "Allow", Action = "sqs:SendMessage", Resource = aws_sqs_queue.lambda_dlq.arn }
    ]
  })
}

resource "aws_scheduler_schedule" "inventory" {
  name                         = var.function_name
  group_name                   = aws_scheduler_schedule_group.inventory.name
  schedule_expression          = var.event_cron
  schedule_expression_timezone = "UTC"
  state                        = var.schedule_enabled ? "ENABLED" : "DISABLED"
  depends_on                   = [aws_iam_role_policy.scheduler, aws_lambda_function_event_invoke_config.scheduled]
  flexible_time_window {
    mode = "OFF"
  }
  target {
    arn      = aws_lambda_alias.scheduled.arn
    role_arn = aws_iam_role.scheduler.arn
    input    = <<-JSON
      {"scheduled_time":"<aws.scheduler.scheduled-time>"}
    JSON
    retry_policy {
      maximum_event_age_in_seconds = 3600
      maximum_retry_attempts       = 2
    }
    dead_letter_config {
      arn = aws_sqs_queue.lambda_dlq.arn
    }
  }
}
