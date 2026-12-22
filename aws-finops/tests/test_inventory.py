from pathlib import Path
import re
from unittest.mock import Mock, patch

import pytest
from botocore.exceptions import ClientError

import index


@pytest.fixture
def aws(monkeypatch):
    index.client.cache_clear()
    for k, v in dict(REPORT_TABLE="test", AWS_REGION="us-east-1", SES_REGION="us-east-1", DRY_RUN="true",
                     CHECK_ALL_REGIONS="false", REGIONS="us-east-1",
                     EMAIL_IDENTITY="sender@example.org", TO_ADDRESS="owner@example.org",
                     KEEP_TAG_KEY="auto-deletion", KEEP_TAG_VALUE="skip-resource").items():
        monkeypatch.setenv(k, v)
    tags = [{"Key": "finops:review", "Value": "true"}, {"Key": "Owner", "Value": "ops"}]
    protected = tags + [{"Key": "auto-deletion", "Value": "skip-resource"}]
    pages = {
        "describe_instances": {"Reservations": [{"Instances": [{"InstanceId": "protected", "Tags": protected}]}]},
        "describe_volumes": {"Volumes": [{"State": "available", "VolumeId": "disk", "Tags": tags}]},
        "describe_load_balancers": {"LoadBalancers": [{"LoadBalancerArn": "alb", "Type": "application", "LoadBalancerName": "app"}], "LoadBalancerDescriptions": [{"LoadBalancerName": "lb", "Instances": []}]},
        "describe_db_clusters": {"DBClusters": [{"DBClusterIdentifier": "cluster"}]},
        "describe_db_instances": {"DBInstances": [{"DBInstanceIdentifier": "db"}]},
        "list_clusters": {"clusters": ["eks"]},
        "list_clusters_v2": {"ClusterInfoList": [{"ClusterName": "active", "State": "ACTIVE"}]},
        "list_nodegroups": {"nodegroups": ["nodes"]},
        "list_streams": {"StreamNames": ["live"]},
    }
    api = Mock()
    api.get_paginator.side_effect = lambda operation: Mock(paginate=Mock(return_value=[pages[operation]]))
    api.describe_addresses.return_value = {"Addresses": [{"PublicIp": "192.0.2.1"}]}
    api.describe_tags.side_effect = lambda **kw: {"TagDescriptions": [
        {"ResourceArn": "alb", "Tags": protected} if "ResourceArns" in kw
        else {"LoadBalancerName": "lb", "Tags": protected}
    ]}
    api.list_tags_for_stream.return_value = {"Tags": [], "HasMoreTags": False}
    api.describe_nodegroup.return_value = {"nodegroup": {}}
    api.list_domain_names.return_value = {"DomainNames": [{"DomainName": "active"}]}
    api.describe_regions.return_value = {"Regions": [{"RegionName": "us-east-1"}]}
    with patch("boto3.client", return_value=api):
        yield api
    assert {call[0] for call in api.method_calls} <= {
        "get_paginator", "describe_addresses", "describe_tags", "describe_nodegroup",
        "list_domain_names", "describe_regions", "send_email", "put_item", "list_tags_for_stream"
    }


@pytest.mark.parametrize("setting", ["false", "", "0", "yes", " true"])
def test_no_live_mode(aws, monkeypatch, setting):
    monkeypatch.setenv("DRY_RUN", setting)
    with pytest.raises(ValueError):
        index.lambda_handler({}, None)
    assert not aws.mock_calls


def test_inventory_ignores_event_and_reports_only_opt_ins(aws, monkeypatch):
    monkeypatch.setenv("CHECK_ALL_REGIONS", "true")
    result = index.lambda_handler({"dry_run": False, "regions": ["other"]}, None)
    assert result == {"dry_run": True, "observed": 11, "reviews": 1}
    body = aws.send_email.call_args.kwargs["Message"]["Body"]["Text"]["Data"]
    assert "classic ELB protected" in body
    assert body.endswith("us-east-1 detached volume disk")
    assert "other" not in body


def test_unreadable_tags_fail_scan(aws):
    aws.describe_tags.side_effect = PermissionError()
    with pytest.raises(RuntimeError, match="Incomplete"):
        index.lambda_handler({}, None)
    assert "INCOMPLETE" in aws.send_email.call_args.kwargs["Message"]["Subject"]["Data"]


def test_ses_failure(aws):
    aws.send_email.side_effect = TimeoutError()
    with pytest.raises(TimeoutError):
        index.lambda_handler({}, None)


@pytest.mark.parametrize("tags", [None, {}, {"Owner": "a"}, {"finops:review": "true"},
                                  [{"Key": "x", "Value": "y"}] * 2])
def test_unclassified(tags):
    assert index.classification(tags, "x", "y") == "unclassified"


def test_iam_has_only_inventory_and_report():
    root = Path(__file__).parents[1]
    policy = (root / "iam-policy.tf").read_text()
    blocks = re.findall(r"actions\s*=\s*\[([^\]]+)\]", policy)
    assert len(blocks) == 6
    actions = re.findall(r'"([^"]+)"', " ".join(blocks))
    assert "elasticloadbalancing:DescribeTags" in actions
    assert all(a.split(":")[1].startswith(("List", "Describe")) or a in {
        "xray:PutTraceSegments", "xray:PutTelemetryRecords",
        "ses:SendEmail", "sqs:SendMessage", "logs:CreateLogStream", "logs:PutLogEvents", "dynamodb:PutItem"
    } for a in actions)
    assert "aws_ses_email_identity.email_identity.arn" in policy
    assert "ses:Recipients" in policy


def test_scheduled_duplicate_has_one_delivery(aws):
    event = {"scheduled_time": "2026-02-01T23:00:00Z"}
    aws.put_item.side_effect = [None, ClientError({"Error": {"Code": "ConditionalCheckFailedException"}}, "PutItem")]
    index.lambda_handler(event, None)
    assert index.lambda_handler(event, None)["duplicate"]
    assert aws.put_item.call_args.kwargs["ConditionExpression"] == "attribute_not_exists(occurrence)"
    aws.send_email.assert_called_once()


def test_claim_failure_blocks_delivery(aws):
    aws.put_item.side_effect = ClientError({"Error": {"Code": "AccessDeniedException"}}, "PutItem")
    with pytest.raises(ClientError):
        index.lambda_handler({"scheduled_time": "2026-02-01T23:00:00Z"}, None)
    aws.send_email.assert_not_called()


def test_paginated_protection(aws):
    aws.list_tags_for_stream.side_effect = [
        {"Tags": [{"Key": "Owner", "Value": "ops"}, {"Key": "finops:review", "Value": "true"}], "HasMoreTags": True},
        {"Tags": [{"Key": "auto-deletion", "Value": "skip-resource"}], "HasMoreTags": False},
    ]
    index.lambda_handler({}, None)
    assert aws.list_tags_for_stream.call_args.kwargs["ExclusiveStartTagKey"] == "finops:review"
    assert "stream protected" in aws.send_email.call_args.kwargs["Message"]["Body"]["Text"]["Data"]


def test_timeout_reserves_reporting_budget(aws):
    context = Mock()
    context.get_remaining_time_in_millis.return_value = 12000
    with pytest.raises(RuntimeError, match="Incomplete"):
        index.lambda_handler({}, context)
    aws.get_paginator.assert_not_called()
    aws.send_email.assert_called_once()


def test_clients_reused_across_warm_invocations(aws):
    with patch("boto3.client", return_value=aws) as factory:
        index.lambda_handler({}, None)
        first = factory.call_count
        index.lambda_handler({}, None)
        assert factory.call_count == first > 0
