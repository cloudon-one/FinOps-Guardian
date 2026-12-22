"""Read-only inventory. An observation is never authorization to modify a resource."""
import logging
import os
import time
from datetime import datetime
from functools import lru_cache
from collections import Counter

import boto3
from botocore.config import Config
from botocore.exceptions import ClientError

from send_mail import send_email

LOG = logging.getLogger(__name__)
LOG.setLevel(logging.INFO)
CLIENT_CONFIG = Config(connect_timeout=2, read_timeout=5,
                       retries={"mode": "standard", "total_max_attempts": 3})
# Sending email has no idempotency token. Never retry an ambiguous response.
DELIVERY_CONFIG = CLIENT_CONFIG.merge(Config(retries={"mode": "standard", "total_max_attempts": 1}))


@lru_cache(maxsize=64)
def client(service, region):
    config = DELIVERY_CONFIG if service in {"ses", "dynamodb"} else CLIENT_CONFIG
    return boto3.client(service, region_name=region, config=config)


def classification(tags, key, value):
    """Missing or ambiguous metadata cannot qualify a resource for review."""
    if not tags:
        return "unclassified"
    if isinstance(tags, list):
        mapping = {t["Key"]: t["Value"] for t in tags}
        if len(mapping) != len(tags):
            return "unclassified"
        tags = mapping
    if key in tags:
        return "protected" if tags[key] == value else "unclassified"
    if tags.get("finops:review") == "true" and tags.get("Owner", "").strip():
        return "owner review only"
    return "unclassified"


def pages(api, operation, field, **kwargs):
    for page in api.get_paginator(operation).paginate(**kwargs):
        yield from page.get(field, [])


def inventory(service, region):
    api = client(service, region)
    if service == "ec2":
        for reservation in pages(api, "describe_instances", "Reservations"):
            for item in reservation["Instances"]:
                yield "instance", item["InstanceId"], item.get("Tags")
        for volume in pages(api, "describe_volumes", "Volumes"):
            if volume["State"] == "available":
                yield "detached volume", volume["VolumeId"], volume.get("Tags")
        for address in api.describe_addresses()["Addresses"]:
            if not address.get("AssociationId"):
                yield "unassociated IP", address["PublicIp"], address.get("Tags")
    elif service == "elb":
        for lb in pages(api, "describe_load_balancers", "LoadBalancerDescriptions"):
            if not lb["Instances"]:
                name = lb["LoadBalancerName"]
                entries = api.describe_tags(LoadBalancerNames=[name])["TagDescriptions"]
                tags = [e["Tags"] for e in entries if e["LoadBalancerName"] == name]
                yield "empty classic ELB", name, tags[0] if len(tags) == 1 else None
    elif service == "elbv2":
        for lb in pages(api, "describe_load_balancers", "LoadBalancers"):
            arn = lb["LoadBalancerArn"]
            entries = api.describe_tags(ResourceArns=[arn])["TagDescriptions"]
            tags = [e["Tags"] for e in entries if e["ResourceArn"] == arn]
            yield lb["Type"] + " LB", lb["LoadBalancerName"], tags[0] if len(tags) == 1 else None
    elif service == "rds":
        for kind in ("DBCluster", "DBInstance"):
            for db in pages(api, "describe_db_" + kind[2:].lower() + "s", kind + "s"):
                yield kind, db[kind + "Identifier"], db.get("TagList")
    elif service == "eks":
        for cluster in pages(api, "list_clusters", "clusters"):
            for name in pages(api, "list_nodegroups", "nodegroups", clusterName=cluster):
                node = api.describe_nodegroup(clusterName=cluster, nodegroupName=name)["nodegroup"]
                yield "node group", f"{cluster}/{name}", node.get("tags")
    elif service == "kinesis":
        for name in pages(api, "list_streams", "StreamNames"):
            tags = []
            params = {"StreamName": name}
            while True:
                page = api.list_tags_for_stream(**params)
                tags.extend(page["Tags"])
                if not page["HasMoreTags"]:
                    break
                after = page["Tags"][-1]["Key"]
                if after == params.get("ExclusiveStartTagKey"):
                    raise ValueError("Repeated tag page")
                params["ExclusiveStartTagKey"] = after
            yield "stream", name, tags
    elif service == "kafka":
        for cluster in pages(api, "list_clusters_v2", "ClusterInfoList"):
            yield "MSK", cluster["ClusterName"], cluster.get("Tags")
    elif service == "opensearch":
        for domain in api.list_domain_names()["DomainNames"]:
            yield "domain", domain["DomainName"], None


SERVICES = ("ec2", "elb", "elbv2", "rds", "eks", "kinesis", "kafka", "opensearch")


def claim_delivery(scheduled_time):
    """Suppress duplicate scheduled sends. A claim is not proof of SES acceptance."""
    occurrence = datetime.fromisoformat(scheduled_time)
    if occurrence.tzinfo is None:
        raise ValueError("Schedule time must include a timezone")
    try:
        client("dynamodb", os.environ["AWS_REGION"]).put_item(
            TableName=os.environ["REPORT_TABLE"],
            Item={
                "occurrence": {"S": str(int(occurrence.timestamp()))},
                "expires": {"N": str(int(time.time()) + 15 * 86400)},
            },
            ConditionExpression="attribute_not_exists(occurrence)",
        )
    except ClientError as error:
        if error.response["Error"]["Code"] == "ConditionalCheckFailedException":
            return False
        raise
    return True


def lambda_handler(event, context):
    env = os.environ
    if env.get("DRY_RUN", "true").lower() != "true":
        raise ValueError("This function supports inventory only")
    key = env.get("KEEP_TAG_KEY", "auto-deletion").strip()
    value = env.get("KEEP_TAG_VALUE", "skip-resource").strip()
    if not key or not value:
        raise ValueError("Protection tag must have a key and value")
    regions = env.get("REGIONS", env["AWS_REGION"]).split(",")
    if env.get("CHECK_ALL_REGIONS", "false").lower() == "true":
        regions = [r["RegionName"] for r in client("ec2", env["AWS_REGION"]).describe_regions()["Regions"]]
    if not regions or any(not r.strip() for r in regions):
        raise ValueError("Empty inventory region")
    counts = Counter()
    review_count = 0
    reviews, failures = [], []
    for region in sorted(set(r.strip() for r in regions)):
        for service in SERVICES:
            # Leave time for an incomplete report before the hard Lambda timeout.
            if context is not None and context.get_remaining_time_in_millis() < 25000:
                failures.append(f"{region} {service} (time budget)")
                continue
            try:
                for kind, name, tags in inventory(service, region):
                    if context is not None and context.get_remaining_time_in_millis() < 25000:
                        raise TimeoutError("Scan time budget exhausted")
                    status = classification(tags, key, value)
                    counts[f"{region} {kind} {status}"] += 1
                    if status == "owner review only":
                        review_count += 1
                        if len(reviews) < 200:
                            reviews.append(f"{region} {kind} {name}")
            except Exception:
                LOG.exception("Inventory failed for %s in %s", service, region)
                failures.append(f"{region} {service}")
    LOG.info("Inventory completed with %d failed scans", len(failures))
    scheduled_time = event.get("scheduled_time")
    if scheduled_time and not claim_delivery(scheduled_time):
        LOG.info("Duplicate delivery suppressed")
        return {"dry_run": True, "duplicate": True}
    send_email(client("ses", env["SES_REGION"]), env["EMAIL_IDENTITY"], env["TO_ADDRESS"],
               counts, reviews, failures)
    if failures:
        raise RuntimeError(f"Incomplete inventory, {len(failures)} scans failed")
    return {"dry_run": True, "observed": sum(counts.values()), "reviews": review_count}
