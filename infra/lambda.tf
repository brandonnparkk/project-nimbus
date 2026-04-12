# ---------------------------------------------------------------------------
# Lambda Functions — Collector and API Reader
# ---------------------------------------------------------------------------

# ===========================================================================
# PACKAGING
# ===========================================================================
# Terraform's archive_file data source zips your Python code at plan time.
# The source_code_hash tells Lambda whether the code has changed since
# the last deploy — if the hash is different, Lambda updates the function.
# If it's the same, nothing happens.
# ===========================================================================

data "archive_file" "collector" {
  type        = "zip"
  source_file = "${path.module}/lambdas/collector/handler.py"
  output_path = "${path.module}/lambdas/collector/handler.zip"
}

data "archive_file" "api_reader" {
  type        = "zip"
  source_file = "${path.module}/lambdas/api_reader/handler.py"
  output_path = "${path.module}/lambdas/api_reader/handler.zip"
}

# ===========================================================================
# LOG GROUPS
# ===========================================================================
# We create the CloudWatch Log Groups ourselves instead of letting Lambda
# auto-create them. Why? Because auto-created log groups have NO retention
# policy — logs accumulate forever. By creating them in Terraform, we set
# a 14-day retention, keeping logs useful for debugging without long-term
# cost accumulation.
#
# The log group name MUST follow the /aws/lambda/{function-name} pattern.
# Lambda writes to this exact path automatically.
# ===========================================================================

resource "aws_cloudwatch_log_group" "collector" {
  name              = "/aws/lambda/${local.name_prefix}-collector"
  retention_in_days = 14

  tags = {
    Name = "${local.name_prefix}-collector-logs"
  }
}

resource "aws_cloudwatch_log_group" "api_reader" {
  name              = "/aws/lambda/${local.name_prefix}-api-reader"
  retention_in_days = 14

  tags = {
    Name = "${local.name_prefix}-api-reader-logs"
  }
}

# ===========================================================================
# COLLECTOR LAMBDA
# ===========================================================================

resource "aws_lambda_function" "collector" {
  function_name = "${local.name_prefix}-collector"
  description   = "Collects CloudWatch metrics and Cost Explorer data, evaluates thresholds, writes to DynamoDB"

  # --- Code packaging ---
  # filename points to the zip created by archive_file above.
  # source_code_hash is how Terraform detects code changes. The archive_file
  # data source computes a hash of the zip contents. If your Python code
  # changes, the hash changes, and Terraform updates the Lambda function.
  filename         = data.archive_file.collector.output_path
  source_code_hash = data.archive_file.collector.output_base64sha256

  # --- Runtime configuration ---
  # handler format is "filename.function_name" — our file is handler.py
  # and the function is lambda_handler, so: handler.lambda_handler
  runtime = "python3.13"
  handler = "handler.lambda_handler"

  # --- Execution role from Phase 1 ---
  role = aws_iam_role.lambda_execution.arn

  # --- Resource limits ---
  # timeout: how long the function can run before Lambda kills it.
  # 60 seconds is generous for API calls to CloudWatch + Cost Explorer.
  # memory_size: 128 MB is the minimum. Boto3 API calls are not memory-intensive.
  timeout     = 60
  memory_size = 128

  # --- Environment variables ---
  # These are how the Python code knows which DynamoDB table to write to
  # and which SNS topic to publish to. The code reads them with:
  #   os.environ["DYNAMODB_TABLE"]
  #   os.environ["SNS_TOPIC_ARN"]
  # By passing them as env vars instead of hardcoding, the same code
  # works across dev/staging/prod — only the Terraform config changes.
  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.metrics.name
      SNS_TOPIC_ARN  = aws_sns_topic.alerts.arn
    }
  }

  # Ensure the log group exists before the function runs
  depends_on = [aws_cloudwatch_log_group.collector]

  tags = {
    Name = "${local.name_prefix}-collector"
  }
}

# ===========================================================================
# API READER LAMBDA
# ===========================================================================

resource "aws_lambda_function" "api_reader" {
  function_name = "${local.name_prefix}-api-reader"
  description   = "Reads metrics from DynamoDB and returns JSON for the frontend dashboard"

  filename         = data.archive_file.api_reader.output_path
  source_code_hash = data.archive_file.api_reader.output_base64sha256

  runtime = "python3.13"
  handler = "handler.lambda_handler"
  role    = aws_iam_role.lambda_execution.arn

  # Shorter timeout for the API reader — it's just a DynamoDB query.
  # API Gateway has a 29-second hard limit anyway, so going higher
  # than that wouldn't help.
  timeout     = 10
  memory_size = 128

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.metrics.name
    }
  }

  depends_on = [aws_cloudwatch_log_group.api_reader]

  tags = {
    Name = "${local.name_prefix}-api-reader"
  }
}