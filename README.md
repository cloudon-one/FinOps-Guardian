<p align="center">
  <img src="https://img.shields.io/badge/GCP-Cloud_Functions-4285F4?style=for-the-badge&logo=google-cloud&logoColor=white" alt="GCP">
  <img src="https://img.shields.io/badge/AWS-Lambda-FF9900?style=for-the-badge&logo=amazon-web-services&logoColor=white" alt="AWS">
  <img src="https://img.shields.io/badge/Python-3.12-3776AB?style=for-the-badge&logo=python&logoColor=white" alt="Python">
  <img src="https://img.shields.io/badge/OpenTofu-1.13.12-7B42BC?style=for-the-badge&logo=opentofu&logoColor=white" alt="OpenTofu">
  <img src="https://img.shields.io/badge/License-MIT-green?style=for-the-badge" alt="License">
</p>

# FinOps Guardian

FinOps Guardian reports cloud resources and cost recommendations. The AWS job is inventory-only. Resource changes require a separate manual approval process.

| Component | Purpose | Delivery |
|---|---|---|
| [AWS Lambda](aws-finops/README.md) | Inventory and owner review across seven services | SES email and SNS alarms |
| [GCP Cloud Functions](gcp-finops/README.md) | Project or organization recommendations | Slack via Secret Manager and Cloud Monitoring |

**Upgrading an existing deployment?** Read both migration guides and the [operations policy](OPERATIONS.md) before planning. AWS rejects live mode and defaults to the deployment region. GCP requires explicit backend settings and an existing secret. Both modules require alert destinations.

## Local development

Use Python 3.12 and OpenTofu 1.13.12 on Linux x86_64. From the repository root run

```bash
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install --require-hashes -r requirements-dev.txt -r aws-finops/files/requirements.txt -r gcp-finops/scripts/cloudfunctions/recommender-checker/requirements.txt
python -m pip check
scripts/install-tofu.sh "$PWD/.venv/bin"
scripts/validate.sh
```

The installer verifies the Linux archive checksum. On another platform install the pinned OpenTofu release from the vendor with platform-specific verification. Validation runs pytest, formatting, backend-disabled initialization, validation and mocked OpenTofu plans. It needs registry access for initial downloads and no cloud credentials. Use a fresh checkout for local validation if a deployment backend is already configured.

CI reports measured coverage on each run and enforces 85% for AWS and 80% for GCP. The security workflow checks Git history, dependency advisories and infrastructure configuration. Build artifacts contain both function ZIPs and SHA256SUMS. See [operations](OPERATIONS.md) for release review.

## Supported Recommenders

All 10 are enabled by default and individually toggleable via environment variables.

| Category | Recommender ID | Detects |
|----------|---------------|---------|
| **Idle Resources** | `google.compute.instance.IdleResourceRecommender` | Idle VM instances |
| | `google.compute.disk.IdleResourceRecommender` | Idle persistent disks |
| | `google.compute.image.IdleResourceRecommender` | Unused custom images |
| | `google.compute.address.IdleResourceRecommender` | Idle static IP addresses |
| | `google.cloudsql.instance.IdleRecommender` | Idle Cloud SQL instances |
| **Right-Sizing** | `google.compute.instance.MachineTypeRecommender` | VM instance right-sizing |
| | `google.compute.instanceGroupManager.MachineTypeRecommender` | MIG machine type optimization |
| | `google.cloudsql.instance.OverprovisionedRecommender` | Cloud SQL right-sizing |
| **Cost Optimization** | `google.compute.commitment.UsageCommitmentRecommender` | Usage-based CUD recommendations |
| | `google.cloudbilling.commitment.SpendBasedCommitmentRecommender` | Spend-based cost savings |

## License

MIT License. See [LICENSE](LICENSE) for details.

**Issues & Support:** [Open a GitHub issue](../../issues) with environment details and redacted logs.

## Restricted build networks

When registry.opentofu.org is unavailable, the optional Linux amd64 cache script verifies the same provider releases from the OpenTofu GitHub organization. It uses pinned SHA-256 digests. The validation script passes the mirror path only to backend-disabled initialization.

```bash
export TOFU_PROVIDER_MIRROR="$HOME/.cache/finops-providers"
scripts/cache-providers.sh "$TOFU_PROVIDER_MIRROR"
scripts/validate.sh
```
