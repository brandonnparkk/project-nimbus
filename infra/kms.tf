# ---------------------------------------------------------------------------
# KMS — Customer-managed encryption key
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# KMS key policy — controls who can manage and use this key
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "kms_key_policy" {
    # Allow the root account full access to the key.
    # This does NOT give everyone access — it enables IAM policies
    # to grant access to specific roles/users in this account.
    statement {
        sid = "EnableRootAccountAccess"
        effect = "Allow"

        principals {
            type = "AWS"
            identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
        }

        actions = ["kms:*"]
        resources = ["*"]
    }

    # Allow the Lambda execution role to use the key for encrypt/decrypt
    statement {
        sid = "AllowLambdaKeyUsage"
        effect = "Allow"

        principals {
            type = "AWS"
            identifiers = [aws_iam_role.lambda_execution.arn]
        }

        actions = [
            "kms:Encrypt",
            "kms:Decrypt",
            "kms:GenerateDataKey",
            "kms:DescribeKey",
        ]

        resources=["*"]
    }

    # Allow SNS service to use the key for message encryption
    statement {
        sid = "AllowSNSKeyUsage"
        effect = "Allow"

        principals {
            type = "Service"
            identifiers = ["sns.amazonaws.com"]
        }

        actions = [
            "kms:Decrypt",
            "kms:GenerateDataKey",
            "kms:DescribeKey"
        ]

        resources = ["*"]

        condition {
            test = "StringEquals"
            variable = "aws:SourceAccount"
            values = [data.aws_caller_identity.current.account_id]
        }
    }
}

# ---------------------------------------------------------------------------
# KMS key resource
# ---------------------------------------------------------------------------
resource "aws_kms_key" "main" {
    description = "Encryption key for ${local.name_prefix} project"
    deletion_window_in_days = 30
    enable_key_rotation = true
    policy = data.aws_iam_policy_document.kms_key_policy.json

    tags = {
        Name = "${local.name_prefix}-main-key"
    }
}

# ---------------------------------------------------------------------------
# KMS alias — human-readable name for the key
# ---------------------------------------------------------------------------
resource "aws_kms_alias" "main" {
    name = "alias/${local.name_prefix}-main"
    target_key_id = aws_kms_key.main.key_id
}