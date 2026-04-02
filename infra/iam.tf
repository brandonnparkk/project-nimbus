# ---------------------------------------------------------------------------
# IAM — Lambda execution roles and policies (least privilege)
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# Trust policy — allows Lambda service to assume this role
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "lambda_assume_role" {
    statement {
        sid = "LambdaAssumeRole"
        effect = "Allow"
        actions = ["sts:AssumeRole"]

        principals {
            type = "Service"
            identifiers = ["lambda.amazonaws.com"]
        }

        # prevents the "confused deputy attack", a malicious actor in a different account can trick a service into using your role.
        condition {
            test = "StringEquals"
            variable = "aws:SourceAccount"
            values = [data.aws_caller_identity.current.account_id]
        }
    }
}

# ---------------------------------------------------------------------------
# Lambda execution role — shared by both Lambda functions
# ---------------------------------------------------------------------------
resource "aws_iam_role" "lambda_execution" {
    name = "${local.name_prefix}-lambda-execution"
    assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

# ---------------------------------------------------------------------------
# Attach AWS managed policy — basic Lambda logging to CloudWatch
# Uses aws_iam_role_policy_attachment (not deprecated managed_policy_arns)
# ---------------------------------------------------------------------------
resource "aws_iam_role_policy_attachment" "lambda_basic_logging" {
  role       = aws_iam_role.lambda_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# ---------------------------------------------------------------------------
# Custom policy — CloudWatch metrics read access
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "cloudwatch_read" {
   statement {
    # statement ID
    sid = "CloudWatchMetricsRead"
    # grants permissions
    effect = "Allow"
    # the specific API action being allowed
    actions = [
        "cloudwatch:GetMetricData",
        "cloudwatch:GetMetricStatistics",
        "cloudwatch:ListMetrics",
        "cloudwatch:DescribeAlarms",
    ]
    # CloudWatch metrics APIs and Cost Explorer APIs don't support resource-level permissions
    resources = ["*"]
   } 

   statement {
    sid = "CostExplorerRead"
    effect = "Allow"
    actions = [
        "ce:GetCostAndUsage",
        "ce:GetCostForecast"
    ]
    resources = ["*"]
   }
}

resource "aws_iam_policy" "cloudwatch_read" {
    name = "${local.name_prefix}-cloudwatch-read"
    description = "Allow Lambda to read CloudWatch metrics and Cost Explorer data"
    policy = data.aws_iam_policy_document.cloudwatch_read.json
}

resource "aws_iam_role_policy_attachment" "lambda_cloudwatch_read" {
    role = aws_iam_role.lambda_execution.name
    policy_arn = aws_iam_policy.cloudwatch_read.arn
}

# ---------------------------------------------------------------------------
# Custom policy — DynamoDB read/write (scoped to metrics table)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "dynamodb_readwrite" {
  statement {
    sid    = "DynamoDBTableAccess"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem",
      "dynamodb:GetItem",
      "dynamodb:Query",
      "dynamodb:Scan",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
    ]
    resources = [
      "arn:aws:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/${local.name_prefix}-metrics",
      "arn:aws:dynamodb:${var.aws_region}:${data.aws_caller_identity.current.account_id}:table/${local.name_prefix}-metrics/index/*",
    ]
  }
}

resource "aws_iam_policy" "dynamodb_readwrite" {
  name        = "${local.name_prefix}-dynamodb-readwrite"
  description = "Allow Lambda to read/write to the metrics DynamoDB table"
  policy      = data.aws_iam_policy_document.dynamodb_readwrite.json
}

resource "aws_iam_role_policy_attachment" "lambda_dynamodb_readwrite" {
  role       = aws_iam_role.lambda_execution.name
  policy_arn = aws_iam_policy.dynamodb_readwrite.arn
}

# ---------------------------------------------------------------------------
# Custom policy — SNS publish (scoped to alerts topic)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "sns_publish" {
  statement {
    sid     = "SNSPublishAlerts"
    effect  = "Allow"
    actions = ["sns:Publish"]
    resources = [
      "arn:aws:sns:${var.aws_region}:${data.aws_caller_identity.current.account_id}:${local.name_prefix}-alerts",
    ]
  }
}

resource "aws_iam_policy" "sns_publish" {
  name        = "${local.name_prefix}-sns-publish"
  description = "Allow Lambda to publish to the alerts SNS topic"
  policy      = data.aws_iam_policy_document.sns_publish.json
}

resource "aws_iam_role_policy_attachment" "lambda_sns_publish" {
  role       = aws_iam_role.lambda_execution.name
  policy_arn = aws_iam_policy.sns_publish.arn
}

# ---------------------------------------------------------------------------
# Custom policy — KMS encrypt/decrypt (scoped to our key)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "kms_usage" {
    statement {
        sid = "KMSEncryptDecrypt"
        effect = "Allow"
        actions = [
            "kms:Encrypt",
            "kms:Decrypt",
            "kms:GenerateDataKey",
            "kms:DescribeKey"
        ]
        resources = [aws_kms_key.main.arn]
    }
}

resource "aws_iam_policy" "kms_usage" {
    name = "${local.name_prefix}-kms-usage"
    description = "Allow Lambda to use the project KMS key for encrypt/decrypt"
    policy = data.aws_iam_policy_document.kms_usage.json
}

resource "aws_iam_role_policy_attachment" "lambda_kms_usage" {
    role       = aws_iam_role.lambda_execution.name
    policy_arn = aws_iam_policy.kms_usage.arn
}