# AWS inventory and owner review

EventBridge Scheduler targets the published Lambda version behind the scheduled alias. The schedule starts **disabled**. When enabled it runs at 23:00 UTC by default. Lambda counts EC2 instances, detached EBS volumes, unassociated addresses, empty classic and all modern load balancers, RDS clusters and instances, EKS node groups, Kinesis streams, provisioned and serverless MSK clusters and OpenSearch domains. The email contains counts by region and category plus up to 200 owner review requests. A running resource is never assumed to be idle.

## Migration and deployment

1. Pause the old EventBridge rule. Account for queued invocations, revoke legacy cleanup grants and inspect CloudTrail for past mutations. Do not replay old events against an older Lambda version. Review the [state migration checklist](../OPERATIONS.md).
2. Use the same function_name as the existing deployment. OpenTofu moved blocks retain the Lambda function, role, log group and inventory policy attachment. Expect the old rule, target, trigger permissions, packaging helpers and redundant policies to retire. Reject a plan that replaces the existing Lambda or drops the log group. Check external consumers of the former eventbridge_rule_arn output. The new output is scheduler_arn.
3. Check SES identity verification in the sending region, including the recipient in the sandbox. Confirm the SNS subscription in the deployment region. Ensure the account can reserve one unit of concurrency while retaining AWS's unreserved minimum. Inspect any external role grants or policy attachments.
4. From the repository root with Python 3.12 and pip, run the following for an isolated deployment account. Configure a restricted encrypted state backend first. Supply a private tfvars file.

```bash
python scripts/build-inventory.py
tofu -chdir=aws-finops init
tofu -chdir=aws-finops plan -var-file=staging.tfvars
```

5. Deploy only the reviewed plan. Verify the scheduled alias in staging with an empty manual event. Use a unique scheduled_time in UTC for a duplicate-delivery test. Verify the receipt of one email across two invocations with the same timestamp. Simulate an inventory read failure, check the incomplete report and error alarm, and check asynchronous failure records in SQS. Set schedule_enabled to true in a separate reviewed plan.

## Example inputs

```hcl
aws_region        = "us-east-1"
ses_region        = "us-east-1"
email_identity    = "reports@example.org"
to_address        = "ops@example.org"
sns_topic_arn     = "arn:aws:sns:us-east-1:123456789012:alerts"
inventory_regions = ["us-east-1"]
keep_tag_key      = { "auto-deletion" = "skip-resource" }
dry_run           = true
schedule_enabled  = false
```

By default only the deployment region is scanned. Set inventory_regions explicitly for wider coverage. check_all_regions overrides the list with enabled regions. Adjust function_timeout based on duration and throttling metrics. The handler reserves time for an incomplete report where possible. If large scans regularly approach the 15-minute ceiling, partition them across separate deployments.

## Permissions and recovery

- The protection tag wins. Conflicting values, missing metadata and failed reads never authorize action. Review requires both finops:review=true and a nonempty Owner. OpenSearch domains are count-only. Live cleanup is rejected by OpenTofu and Python. Follow the [manual operations policy](../OPERATIONS.md).
- Only the scheduling role can invoke the alias under the supplied Scheduler trust policy. Its trust is scoped to the account and schedule group. The Lambda role reads inventory and writes only reporting data, failure messages, logs and traces. No role for resource remediation is provisioned.
- Scheduler retries target delivery twice within one hour. Lambda function-error retries are disabled. Delivery failures and asynchronous execution failures arrive as different records in the same encrypted SQS queue. Investigate both before redriving. Do not forward the entire failure envelope as the original event.
- A conditional DynamoDB write claims each scheduled timestamp before SES delivery. Claims expire after 15 days, beyond the 14-day queue retention. A claim can survive a failed or uncertain send. Verify SES and logs before deliberately sending a manual report without scheduled_time. Manual reports have no duplicate suppression.
- On regression, disable the schedule and preserve DLQ evidence, 30-day logs and X-Ray traces. Restore a verified inventory-only version. Never restore the old destructive grants. Budget for DynamoDB on-demand storage and recovery, Scheduler, CloudWatch, SNS, SQS, SES and X-Ray usage.

See [AWS Lambda best practices](https://docs.aws.amazon.com/lambda/latest/dg/best-practices.html), [Scheduler execution roles](https://docs.aws.amazon.com/scheduler/latest/UserGuide/setting-up.html) and [AWS serverless rules](https://github.com/awslabs/serverless-rules/tree/main/docs/rules/lambda).
