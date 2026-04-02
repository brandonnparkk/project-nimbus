# ---------------------------------------------------------------------------
# Outputs — values needed by CI/CD, frontend, or other phases
# ---------------------------------------------------------------------------

output "aws_region" {
    description = "AWS region where resources are deployed"
    value = var.aws_region
}

output "name_prefix" {
    description = "Resource naming prefix for reference"
    value = local.name_prefix
}

# Phase 1: IAM
output "lambda_execution_role_arn" {
    description = "ARN of the Lambda execution IAM role"
    value = aws_iam_role.lambda_execution.arn
}

output "lambda_execution_role_name" {
    description = "Name of the Lambda execution IAM role"
    value = aws_iam_role.lambda_execution.name
}

output "kms_key_arn" {
    description = "ARN of the project KMS encryption key"
    value = aws_kms_key.main.arn
}

output "kms_key_alias" {
    description = "Alias of the project KMS encryption key"
    value = aws_kms_alias.main.name
}