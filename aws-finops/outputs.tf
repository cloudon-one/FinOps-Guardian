# Consolidated outputs

output "lambda_function_arn" {
  description = "ARN of the Lambda function"
  value       = aws_lambda_function.inventory.arn
}

output "lambda_function_name" {
  description = "Name of the Lambda function"
  value       = aws_lambda_function.inventory.function_name
}

output "scheduler_arn" {
  description = "ARN of the EventBridge schedule"
  value       = aws_scheduler_schedule.inventory.arn
}

output "dlq_arn" {
  description = "ARN of the Dead Letter Queue"
  value       = aws_sqs_queue.lambda_dlq.arn
}

output "dlq_url" {
  description = "URL of the Dead Letter Queue"
  value       = aws_sqs_queue.lambda_dlq.url
}

output "alarm_arns" {
  description = "ARNs of CloudWatch alarms"
  value = {
    errors              = aws_cloudwatch_metric_alarm.lambda_errors.arn
    throttles           = aws_cloudwatch_metric_alarm.lambda_throttles.arn
    duration            = aws_cloudwatch_metric_alarm.lambda_duration.arn
    scheduler_failures  = aws_cloudwatch_metric_alarm.scheduler_failures.arn
    invocation_failures = aws_cloudwatch_metric_alarm.lambda_invocation_failures.arn
    dlq_messages        = aws_cloudwatch_metric_alarm.dlq_messages.arn
  }
}
