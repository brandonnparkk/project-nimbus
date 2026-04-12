# ---------------------------------------------------------------------------
# Outputs — values needed by CI/CD, frontend, or other phases
# ---------------------------------------------------------------------------

output "aws_region" {
  description = "AWS region where resources are deployed"
  value       = var.aws_region
}

output "name_prefix" {
  description = "Resource naming prefix for reference"
  value       = local.name_prefix
}

# Phase 1: IAM
output "lambda_execution_role_arn" {
  description = "ARN of the Lambda execution IAM role"
  value       = aws_iam_role.lambda_execution.arn
}

output "lambda_execution_role_name" {
  description = "Name of the Lambda execution IAM role"
  value       = aws_iam_role.lambda_execution.name
}

# Phase 1: KMS
output "kms_key_arn" {
  description = "ARN of the project KMS encryption key"
  value       = aws_kms_key.main.arn
}

output "kms_key_alias" {
  description = "Alias of the project KMS encryption key"
  value       = aws_kms_alias.main.name
}

# Phase 2: DynamoDB
output "dynamodb_table_name" {
  description = "Name of the metrics DynamoDB table"
  value       = aws_dynamodb_table.metrics.name
}

output "dynamodb_table_arn" {
  description = "ARN of the metrics DynamoDB table"
  value       = aws_dynamodb_table.metrics.arn
}

# Phase 3: SNS
output "sns_topic_arn" {
  description = "ARN of the alerts SNS topic"
  value       = aws_sns_topic.alerts.arn
}

# Phase 4: Lambda
output "collector_lambda_name" {
  description = "Name of the collector Lambda function"
  value       = aws_lambda_function.collector.function_name
}

output "collector_lambda_arn" {
  description = "ARN of the collector Lambda function"
  value       = aws_lambda_function.collector.arn
}

output "api_reader_lambda_name" {
  description = "Name of the API reader Lambda function"
  value       = aws_lambda_function.api_reader.function_name
}

output "api_reader_lambda_arn" {
  description = "ARN of the API reader Lambda function"
  value       = aws_lambda_function.api_reader.arn
}