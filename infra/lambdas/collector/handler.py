"""
Nimbus Metric Collector Lambda

Runs on a schedule (triggered by EventBridge in Phase 5).
Pulls metrics from CloudWatch and Cost Explorer, evaluates
thresholds, writes results to DynamoDB, and publishes to
SNS if any alert conditions are met.

Environment variables (set by Terraform):
    DYNAMODB_TABLE  — name of the metrics DynamoDB table
    SNS_TOPIC_ARN   — ARN of the alerts SNS topic
"""

import json
import os
import time
from datetime import datetime, timedelta, timezone

import boto3

# ---------------------------------------------------------------------------
# Initialize AWS clients OUTSIDE the handler.
#
# Lambda reuses the execution environment across invocations. By creating
# clients here (at module level), they're created once during the cold start
# and reused for subsequent invocations. Creating them inside the handler
# would add latency to every single call.
# ---------------------------------------------------------------------------
cloudwatch = boto3.client("cloudwatch")
ce = boto3.client("ce")
dynamodb = boto3.resource("dynamodb")
sns = boto3.client("sns")

TABLE_NAME = os.environ["DYNAMODB_TABLE"]
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]
table = dynamodb.Table(TABLE_NAME)

# ---------------------------------------------------------------------------
# Thresholds — configurable alert conditions
#
# In a production system, these would come from a config file, DynamoDB
# settings table, or environment variables. Hardcoding them here keeps
# the MVP simple while making the pattern clear.
# ---------------------------------------------------------------------------
THRESHOLDS = {
    "estimated_charges": 2.50,  # alert if AWS spend exceeds $2.50
    "cpu_utilization": 80.0,    # alert if CPU exceeds 80%
    "lambda_errors": 5,         # alert if more than 5 Lambda errors
}

# TTL: 90 days in seconds
TTL_SECONDS = 90 * 24 * 60 * 60


def get_cloudwatch_metric(namespace, metric_name, stat="Average", period=86400):
    """Pull a single CloudWatch metric for the last 24 hours.

    Args:
        namespace:   AWS namespace (e.g., "AWS/EC2", "AWS/Lambda")
        metric_name: the metric to retrieve (e.g., "CPUUtilization")
        stat:        statistic type — "Average", "Sum", "Maximum"
        period:      aggregation window in seconds (86400 = 1 day)

    Returns:
        The metric value as a float, or None if no data points exist.
    """
    now = datetime.now(timezone.utc)
    response = cloudwatch.get_metric_statistics(
        Namespace=namespace,
        MetricName=metric_name,
        StartTime=now - timedelta(days=1),
        EndTime=now,
        Period=period,
        Statistics=[stat],
    )

    datapoints = response.get("Datapoints", [])
    if not datapoints:
        return None

    # Return the most recent data point
    latest = sorted(datapoints, key=lambda x: x["Timestamp"])[-1]
    return latest[stat]


def get_estimated_charges():
    """Pull the current month's estimated AWS charges from Cost Explorer.

    Cost Explorer returns spend grouped by time period. We request the
    current month and extract the total unblended cost.

    Returns:
        The estimated charges as a float, or None if unavailable.
    """
    now = datetime.now(timezone.utc)
    start_of_month = now.replace(day=1).strftime("%Y-%m-%d")
    today = now.strftime("%Y-%m-%d")

    # Cost Explorer requires start != end
    if start_of_month == today:
        return None

    try:
        response = ce.get_cost_and_usage(
            TimePeriod={"Start": start_of_month, "End": today},
            Granularity="MONTHLY",
            Metrics=["UnblendedCost"],
        )

        results = response.get("ResultsByTime", [])
        if results:
            amount = results[0]["Total"]["UnblendedCost"]["Amount"]
            return float(amount)
    except Exception as e:
        print(f"[WARN] Cost Explorer error: {e}")

    return None


def write_metric(metric_name, value, unit="None"):
    """Write a single metric record to DynamoDB.

    Each record includes:
        - metric_name (partition key): groups data by type
        - timestamp (sort key): epoch seconds for chronological ordering
        - value: the metric reading
        - unit: measurement unit for display
        - expiry_epoch: TTL timestamp for automatic cleanup
    """
    now = int(time.time())
    table.put_item(
        Item={
            "metric_name": metric_name,
            "timestamp": now,
            "value": str(value),  # DynamoDB stores numbers as strings in JSON
            "unit": unit,
            "expiry_epoch": now + TTL_SECONDS,
            "collected_at": datetime.now(timezone.utc).isoformat(),
        }
    )
    print(f"[INFO] Wrote metric: {metric_name} = {value} {unit}")


def check_thresholds(metrics):
    """Evaluate collected metrics against thresholds.

    Args:
        metrics: dict of {metric_name: value}

    Returns:
        List of alert messages for metrics that exceeded their threshold.
    """
    alerts = []
    for metric_name, value in metrics.items():
        if value is None:
            continue
        threshold = THRESHOLDS.get(metric_name)
        if threshold is not None and value > threshold:
            alerts.append(
                f"⚠ {metric_name}: {value} (threshold: {threshold})"
            )
    return alerts


def send_alert(alerts):
    """Publish alert messages to the SNS topic.

    SNS delivers the message to all subscribers (email in our case).
    The Lambda doesn't need to know who receives it or how — it just
    publishes to the topic.
    """
    message = "Nimbus Alert — Threshold Breached\n\n"
    message += "\n".join(alerts)
    message += f"\n\nTimestamp: {datetime.now(timezone.utc).isoformat()}"

    sns.publish(
        TopicArn=SNS_TOPIC_ARN,
        Subject="Nimbus Alert: Threshold Breached",
        Message=message,
    )
    print(f"[INFO] Alert sent with {len(alerts)} breach(es)")


def lambda_handler(event, context):
    """Main entry point — Lambda invokes this function.

    Args:
        event:   the trigger payload (from EventBridge in Phase 5).
                 We don't use its contents for the MVP.
        context: Lambda runtime info (request ID, remaining time, etc.)

    Returns:
        Summary of collected metrics and any alerts triggered.
    """
    print("[INFO] Nimbus collector starting")

    # ------------------------------------------------------------------
    # Step 1: Collect metrics
    # ------------------------------------------------------------------
    metrics = {}

    # AWS estimated charges
    charges = get_estimated_charges()
    if charges is not None:
        metrics["estimated_charges"] = charges
        write_metric("estimated_charges", charges, unit="USD")

    # Lambda invocation errors (across all functions in the account)
    lambda_errors = get_cloudwatch_metric(
        namespace="AWS/Lambda",
        metric_name="Errors",
        stat="Sum",
    )
    if lambda_errors is not None:
        metrics["lambda_errors"] = lambda_errors
        write_metric("lambda_errors", lambda_errors, unit="Count")

    # Lambda invocations count
    lambda_invocations = get_cloudwatch_metric(
        namespace="AWS/Lambda",
        metric_name="Invocations",
        stat="Sum",
    )
    if lambda_invocations is not None:
        metrics["lambda_invocations"] = lambda_invocations
        write_metric("lambda_invocations", lambda_invocations, unit="Count")

    # Lambda duration (average execution time)
    lambda_duration = get_cloudwatch_metric(
        namespace="AWS/Lambda",
        metric_name="Duration",
        stat="Average",
    )
    if lambda_duration is not None:
        metrics["lambda_duration"] = lambda_duration
        write_metric("lambda_duration", lambda_duration, unit="Milliseconds")

    print(f"[INFO] Collected {len(metrics)} metrics")

    # ------------------------------------------------------------------
    # Step 2: Evaluate thresholds and alert if needed
    # ------------------------------------------------------------------
    alerts = check_thresholds(metrics)
    if alerts:
        send_alert(alerts)

    return {
        "statusCode": 200,
        "body": json.dumps({
            "metrics_collected": len(metrics),
            "alerts_triggered": len(alerts),
            "metrics": {k: str(v) for k, v in metrics.items()},
        }),
    }
