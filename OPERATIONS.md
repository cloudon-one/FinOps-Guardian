# Release and recovery policy

## Release checklist

- Platform engineering reviews Python and OpenTofu changes, the generated locks, provider integrity and the effective cloud roles. Require both Security Scan jobs on protected branches. Inspect the check results before using an artifact. Verify its commit and run identifier and run `sha256sum -c SHA256SUMS` inside the extracted artifact. OpenTofu packages reviewed sources locally. Compare their contents against the verified build before authorizing a release.
- The security owner reviews critical findings immediately and high findings within seven days. Record each exception with scope, affected version, compensating controls, named approver and expiry. Reassess monthly and block expired exceptions. Update pinned action SHAs, scanner checksums and the OpenTofu checksum from official releases.
- Refresh Python locks from the repository root using Python 3.12 and uv. Use `uv pip compile --python python3.12 --generate-hashes --no-header --upgrade INPUT -o OUTPUT` for each pair below. Review version changes and rerun validation. Review provider upgrades separately using backend-disabled initialization and commit both lockfiles.

| INPUT | OUTPUT |
|---|---|
| requirements-dev.in | requirements-dev.txt |
| aws-finops/requirements.in | aws-finops/files/requirements.txt |
| gcp-finops/requirements.in | gcp-finops/scripts/cloudfunctions/recommender-checker/requirements.txt |

## Manual resource changes

The reporting functions have no authority to alter inventoried resources. No automatic cleanup path is supported. A report, missing tag or low utilization alone is insufficient.

1. The resource owner opens a change record with the exact account, environment, region, service, resource ID, intended action, impact assessment and rollback procedure. Require explicit service opt-in, current ownership, a complete workload cycle of inactivity evidence and the applicable retention period. Reject unknown evidence and protected resources.
2. Require independent operations approval with an expiry and a maintenance window. For stateful changes require a current backup and a successful isolated restore drill. Keep production stateful changes manual. Use a separate short-lived operator role scoped to the approved action and resource. It must not be able to change approval or protection tags.
3. Recheck identity, scope, current tags, activity, dependencies, recovery evidence and approval immediately before action. Stop on any discrepancy. Process one resource per approval. Record the audit event, outcome and follow-up checks. Restore on unexpected impact.

## Operating cadence

Operations verifies expected report arrivals and failed invocation alarms after each release. For missing reports check scheduler delivery, function errors, permissions and notification endpoints. Preserve redacted logs and check for duplicate deliveries before replay. Follow the component rollback guides. Never include secret values in incident records.

Quarterly, platform engineering and the service owners test notification failures, restricted-role denials, state recovery and backup restoration in an isolated account or project. Record observed recovery time, data loss window, evidence links and corrective owners. Review inherited permissions, unused roles, state access logs and retention. Confirm alert subscriptions still reach the on-call team.

## OpenTofu state migration

- Freeze concurrent writers. Before moving an existing Terraform deployment, back up state securely, record lineage, serial, workspace, provider addresses and remote backend settings. Verify restore access in isolation. Keep historical state access restricted because older snapshots may contain webhook values.
- Use OpenTofu 1.13.12 exclusively after cutover. OpenTofu retains the terraform configuration block, .tf filenames and .terraform.lock.hcl convention. Keep the existing backend location and GCS object prefix. Deployment initialization must use the real backend. Do not reuse a backend-disabled test directory.
- Test against an isolated copy first. Check provider compatibility, especially when moving from a newer Terraform state format and AWS provider 5 to 6. Do not edit state versions or remove checksums. Stop on unsupported state attributes or unexpected replacements. Old module resources can require additional providers during migration. Use the full registry in that case.
- Review a refresh-only plan and then a normal plan, including moved resources, ownership tags, secret detachments, IAM and schedule changes. Confirm account identity before applying. Reconcile any drift before restoring a prior state snapshot. Never run two different state writers concurrently.
- Linux amd64 lock hashes match OpenTofu releases. For other platforms review and add checksums with tofu providers lock -platform for each target. If refreshing pins, update scripts/cache-providers.sh and verify its release hashes against the OpenTofu registry metadata.
