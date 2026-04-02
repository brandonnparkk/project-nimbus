# Project Nimbus

A serverless AWS monitoring and alerting platform built with Terraform. Collects CloudWatch metrics and Cost Explorer data via Lambda functions, stores them in DynamoDB, and sends alerts through SNS — all encrypted with a customer-managed KMS key.

## Architecture

```
┌──────────────┐     ┌──────────────┐     ┌──────────────┐
│  EventBridge │────▶│   Lambda     │────▶│  DynamoDB    │
│  (scheduled) │     │  (collector) │     │  (metrics)   │
└──────────────┘     └──────┬───────┘     └──────────────┘
                            │
                     ┌──────▼───────┐     ┌──────────────┐
                     │   Lambda     │────▶│     SNS      │
                     │  (alerting)  │     │  (alerts)    │
                     └──────────────┘     └──────┬───────┘
                                                 │
                                          ┌──────▼───────┐
                                          │    Email     │
                                          └──────────────┘

         All data encrypted at rest with KMS (customer-managed key)
```

## Project Structure

```
infra/
├── providers.tf             # Terraform/AWS provider versions, default tags
├── backend.tf               # S3 remote state backend
├── variables.tf             # Input variables, validation, locals
├── iam.tf                   # Lambda execution role and least-privilege policies
├── kms.tf                   # Customer-managed encryption key and key policy
├── outputs.tf               # Exported values for downstream phases
├── terraform.tfvars.example # Template for required variable values
├── .terraform.lock.hcl      # Provider dependency lock file
└── .gitignore               # Excludes state files, .terraform/, .tfvars
```

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.11.0
- AWS CLI configured with credentials (`aws configure`)
- An S3 bucket for remote state (default: `project-nimbus-monitoring`)

## Getting Started

```bash
cd infra

# Create your variables file from the template
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values

# Initialize Terraform (downloads providers, configures backend)
terraform init

# Preview changes
terraform plan

# Apply infrastructure
terraform apply
```

## Configuration

| Variable | Description | Default |
|---|---|---|
| `aws_region` | AWS region for all resources | `us-west-2` |
| `environment` | Deployment environment (`dev`, `staging`, `prod`) | `dev` |
| `project_name` | Prefix used for resource naming and tagging | `nimbus` |
| `alert_email` | Email address for SNS alert notifications | *(required, sensitive)* |

## Environments

State is isolated per environment using S3 key paths:

```
s3://project-nimbus-monitoring/
├── env/dev/terraform.tfstate
├── env/staging/terraform.tfstate
└── env/prod/terraform.tfstate
```

## Rollout Phases

| Phase | Scope | Status |
|---|---|---|
| 0 | Project setup — backend, providers, variables | Done |
| 1 | IAM roles/policies, KMS encryption key | Done |
| 2 | DynamoDB, Lambda functions, SNS, EventBridge | Planned |
| 3 | Monitoring, dashboards, CloudWatch alarms | Planned |

## Security

- **Least-privilege IAM** — each policy is scoped to specific resources (table ARNs, topic ARNs, key ARNs)
- **Confused deputy protection** — Lambda assume role requires `aws:SourceAccount` match
- **Encryption at rest** — customer-managed KMS key with automatic annual rotation and 30-day deletion window
- **State encryption** — remote state stored in S3 with `encrypt = true` and native S3 locking
- **Sensitive values** — `terraform.tfvars` is gitignored; `alert_email` is marked sensitive in variable definition
