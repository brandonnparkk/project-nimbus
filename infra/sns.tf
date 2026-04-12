# ---------------------------------------------------------------------------
# SNS — Alert notification topic and email subscription
# ---------------------------------------------------------------------------
# This is the notification layer of my pipeline. When the collector Lambda detects 
# a threshold breach (e.g. spend > $1), it publishes a message to this topic, SNS then delivers
# that message to every subscriber - my email address in this case.

# SNS topic - a named channel that messages flow through
resource "aws_sns_topic" "alerts" {
  name              = "${local.name_prefix}-alerts"
  kms_master_key_id = aws_kms_key.main.id

  tags = {
    Name = "${local.name_prefix}-alerts"
  }
}

# Email subscription - delivers alert messages to your inbox
# IMPORTANT: After running "terraform apply", AWS sends a confirmation email, this must be
# confirmed, Terraform doesn't do this for you. If this isn't confirmed, the emails will not flow,
# but Terraform will show it as created.
resource "aws_sns_topic_subscription" "email_alerts" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}