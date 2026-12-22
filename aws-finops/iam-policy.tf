data "aws_iam_policy_document" "lambda_cleanup_policy" {
  statement {
    sid = "Inventory"
    actions = [
      "ec2:DescribeInstances", "ec2:DescribeRegions", "ec2:DescribeVolumes",
      "ec2:DescribeAddresses", "elasticloadbalancing:DescribeLoadBalancers",
      "elasticloadbalancing:DescribeTags", "rds:DescribeDBInstances",
      "rds:DescribeDBClusters", "eks:ListClusters", "eks:ListNodegroups",
      "eks:DescribeNodegroup", "kinesis:ListStreams", "kinesis:ListTagsForStream", "kafka:ListClustersV2",
      "es:ListDomainNames"
    ]
    resources = ["*"]
  }
  statement {
    sid       = "ReportClaim"
    actions   = ["dynamodb:PutItem"]
    resources = [aws_dynamodb_table.reports.arn]
  }
  statement {
    sid       = "TraceDelivery"
    actions   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
    resources = ["*"]
  }
  statement {
    sid       = "Logging"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.inventory.arn}:*"]
  }
  statement {
    sid       = "FailedEvents"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.lambda_dlq.arn]
  }
  statement {
    sid       = "Report"
    actions   = ["ses:SendEmail"]
    resources = [aws_ses_email_identity.email_identity.arn]
    condition {
      test     = "ForAllValues:StringEquals"
      variable = "ses:Recipients"
      values   = [var.to_address]
    }
  }
}

resource "aws_iam_policy" "lambda_cleanup_policy" {
  name        = "${var.function_name}-policy"
  description = "Read-only AWS inventory and scoped SES reporting"
  policy      = data.aws_iam_policy_document.lambda_cleanup_policy.json
}
