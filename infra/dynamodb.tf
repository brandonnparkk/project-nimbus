# ---------------------------------------------------------------------------
# DynamoDB — Metrics storage table
# ---------------------------------------------------------------------------

resource "aws_dynamodb_table" "metrics" {
  name         = "${local.name_prefix}-metrics"
  billing_mode = "PAY_PER_REQUEST"

  # Keys
  # hash_key (partition key): Dynamo uses this to declare WHICH partition stores the data. All items with same partition are stored together.
  # range_key (sort key): within a partition, items are sorted by this value.
  # using a timestamp, let's me get things like: 'give me everything between timestampA and timestampB'
  hash_key  = "metric_name"
  range_key = "timestamp"

  # Attribute definitions
  # You only define attributes that are used as keys (hash, range, or index keys).
  # DynamoDB is schemaless and your Lambda can write any additional fields without declaring them here.

  attribute {
    name = "metric_name"
    type = "S" # S = String
  }

  attribute {
    name = "timestamp"
    type = "N" # N = Number (epoch seconds)
  }

  # TTL
  # When Lambda writes a metric, it will also write a "expiry_epoch" field, which sets it to current time + 90 days. Dynamo will delete expired items at no cost.
  # without TTL, data would accumulate forever. We are letting it expire after the 90 days.
  ttl {
    attribute_name = "expiry_epoch"
    enabled        = true
  }

  # Encryption at rest with KMS key
  # DynamoDB encrypts data by default using an AWS-owned key. We instead are specifying our own KMS key to:
  #   - have control over who can decrypt the data (via key policy)
  #   - have automatic annual key rotation (enabled in kms.tf)
  #   - audit trail of who accessed the key via CloudTrail
  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.main.arn
  }

  # Deletion protection
  # Prevents accidental deletion via terraform destroy.
  # Set to false for dev so you can tear down easily, but in PROD, this should be set to true.
  deletion_protection_enabled = false

  tags = {
    Name = "${local.name_prefix}-metrics"
  }
}