resource "aws_cloudwatch_log_group" "inventory" {
  name              = "/aws/lambda/${var.function_name}"
  retention_in_days = 30
}

resource "aws_iam_role" "inventory" {
  name = var.function_name
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "inventory" {
  role       = aws_iam_role.inventory.name
  policy_arn = aws_iam_policy.lambda_cleanup_policy.arn
}

resource "aws_lambda_function" "inventory" {
  function_name                  = var.function_name
  description                    = var.function_description
  role                           = aws_iam_role.inventory.arn
  handler                        = "index.lambda_handler"
  runtime                        = "python3.12"
  publish                        = true
  timeout                        = var.function_timeout
  memory_size                    = 512
  reserved_concurrent_executions = 1
  filename                       = "${path.module}/builds/inventory.zip"
  source_code_hash               = filebase64sha256("${path.module}/builds/inventory.zip")
  depends_on                     = [aws_iam_role_policy_attachment.inventory]

  logging_config {
    log_group             = aws_cloudwatch_log_group.inventory.name
    log_format            = "JSON"
    application_log_level = "INFO"
    system_log_level      = "WARN"
  }
  tracing_config {
    mode = "Active"
  }
  environment {
    variables = {
      CHECK_ALL_REGIONS = tostring(var.check_all_regions)
      KEEP_TAG_KEY      = one(keys(var.keep_tag_key))
      KEEP_TAG_VALUE    = one(values(var.keep_tag_key))
      REGIONS           = join(",", length(var.inventory_regions) > 0 ? var.inventory_regions : [var.aws_region])
      DRY_RUN           = tostring(var.dry_run)
      EMAIL_IDENTITY    = var.email_identity
      TO_ADDRESS        = var.to_address
      SES_REGION        = var.ses_region
      REPORT_TABLE      = aws_dynamodb_table.reports.name
    }
  }
}

resource "aws_lambda_alias" "scheduled" {
  name             = "scheduled"
  function_name    = aws_lambda_function.inventory.function_name
  function_version = aws_lambda_function.inventory.version
}

resource "aws_lambda_function_event_invoke_config" "scheduled" {
  function_name                = aws_lambda_function.inventory.function_name
  qualifier                    = aws_lambda_alias.scheduled.name
  maximum_event_age_in_seconds = 3600
  maximum_retry_attempts       = 0
  destination_config {
    on_failure {
      destination = aws_sqs_queue.lambda_dlq.arn
    }
  }
}

# One delivery claim per scheduled occurrence, including duplicate invocations.
resource "aws_dynamodb_table" "reports" {
  name         = "${var.function_name}-report-claims"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "occurrence"
  attribute {
    name = "occurrence"
    type = "S"
  }
  ttl {
    enabled        = true
    attribute_name = "expires"
  }
  point_in_time_recovery {
    enabled = true
  }
}
