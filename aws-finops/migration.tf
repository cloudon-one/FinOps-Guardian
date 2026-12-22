# Retain the Lambda, execution role, log group and inventory attachment.
moved {
  from = module.lambda_function.aws_lambda_function.this[0]
  to   = aws_lambda_function.inventory
}

moved {
  from = module.lambda_function.aws_iam_role.lambda[0]
  to   = aws_iam_role.inventory
}

moved {
  from = module.lambda_function.aws_cloudwatch_log_group.lambda[0]
  to   = aws_cloudwatch_log_group.inventory
}

moved {
  from = module.lambda_function.aws_iam_role_policy_attachment.additional_one[0]
  to   = aws_iam_role_policy_attachment.inventory
}
