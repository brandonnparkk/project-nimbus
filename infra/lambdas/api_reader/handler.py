"""
Nimbus API Reader Lambda

Sits behind API Gateway (Phase 6). When the React frontend
requests metric data, this function queries DynamoDB and returns
JSON. It supports two access patterns:

    GET /metrics
        → returns all available metric names

    GET /metrics/{metric_name}?days=7
        → returns data points for a specific metric over N days

Environment variables (set by Terraform):
    DYNAMODB_TABLE — name of the metrics DynamoDB table
"""

import json
import os
import time
from datetime import datetime, timezone
from decimal import Decimal

import boto3
from boto3.dynamodb.conditions import Key

# ---------------------------------------------------------------------------
# Initialize outside the handler for execution environment reuse
# ---------------------------------------------------------------------------
dynamodb = boto3.resource("dynamodb")
TABLE_NAME = os.environ["DYNAMODB_TABLE"]
table = dynamodb.Table(TABLE_NAME)

# Default number of days to look back when querying metrics
DEFAULT_DAYS = 7
MAX_DAYS = 90  # matches our TTL — no data exists beyond this


class DecimalEncoder(json.JSONEncoder):
    """Handle DynamoDB's Decimal type in JSON serialization.

    DynamoDB returns numbers as Python Decimal objects, which json.dumps()
    can't serialize by default. This encoder converts them to int or float.
    Without this, you'd get: TypeError: Object of type Decimal is not JSON serializable
    """

    def default(self, obj):
        if isinstance(obj, Decimal):
            return int(obj) if obj == int(obj) else float(obj)
        return super().default(obj)


def build_response(status_code, body):
    """Build an API Gateway-compatible HTTP response.

    API Gateway expects a specific response format with statusCode,
    headers (including CORS), and a JSON string body. This helper
    ensures every response follows that format.
    """
    return {
        "statusCode": status_code,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",  # CORS — required for frontend
            "Access-Control-Allow-Methods": "GET,OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type",
        },
        "body": json.dumps(body, cls=DecimalEncoder),
    }


def get_metric_names():
    """Scan the table to find all unique metric names.

    This does a full table scan, which is fine for our low-volume table.
    In a high-traffic production system, you'd maintain a separate
    metadata table or use a GSI to avoid scanning.

    Returns:
        Sorted list of unique metric name strings.
    """
    metric_names = set()
    scan_kwargs = {"ProjectionExpression": "metric_name"}

    # Handle pagination — DynamoDB returns max 1MB per scan
    while True:
        response = table.scan(**scan_kwargs)
        for item in response.get("Items", []):
            metric_names.add(item["metric_name"])

        # If LastEvaluatedKey exists, there are more pages
        if "LastEvaluatedKey" not in response:
            break
        scan_kwargs["ExclusiveStartKey"] = response["LastEvaluatedKey"]

    return sorted(metric_names)


def get_metric_data(metric_name, days):
    """Query data points for a specific metric over the last N days.

    This uses DynamoDB's Query operation (not Scan), which is efficient
    because it targets a specific partition key and range-scans the
    sort key. This is exactly the access pattern we designed the table for.

    Args:
        metric_name: partition key value (e.g., "estimated_charges")
        days: number of days to look back

    Returns:
        List of metric records sorted by timestamp (oldest first).
    """
    days = min(days, MAX_DAYS)
    cutoff = int(time.time()) - (days * 24 * 60 * 60)

    response = table.query(
        KeyConditionExpression=(
            Key("metric_name").eq(metric_name)
            & Key("timestamp").gte(cutoff)
        ),
        ScanIndexForward=True,  # ascending order (oldest first)
    )

    return response.get("Items", [])


def lambda_handler(event, context):
    """Main entry point — API Gateway invokes this function.

    API Gateway (HTTP API) sends the request details in the event:
        - event["routeKey"]           → "GET /metrics" or "GET /metrics/{metric_name}"
        - event["pathParameters"]     → {"metric_name": "cpu_utilization"}
        - event["queryStringParameters"] → {"days": "7"}

    Args:
        event:   API Gateway HTTP API v2 event
        context: Lambda runtime info

    Returns:
        API Gateway-compatible response with JSON body.
    """
    print(f"[INFO] API request: {event.get('routeKey', 'unknown')}")

    try:
        # Extract path parameters and query string
        path_params = event.get("pathParameters") or {}
        query_params = event.get("queryStringParameters") or {}
        metric_name = path_params.get("metric_name")

        # -----------------------------------------------------------------
        # Route: GET /metrics → list all available metric names
        # -----------------------------------------------------------------
        if not metric_name:
            names = get_metric_names()
            return build_response(200, {
                "metrics": names,
                "count": len(names),
            })

        # -----------------------------------------------------------------
        # Route: GET /metrics/{metric_name}?days=7 → get metric data
        # -----------------------------------------------------------------
        try:
            days = int(query_params.get("days", DEFAULT_DAYS))
        except ValueError:
            days = DEFAULT_DAYS

        items = get_metric_data(metric_name, days)

        return build_response(200, {
            "metric_name": metric_name,
            "days": days,
            "data_points": len(items),
            "data": items,
        })

    except Exception as e:
        print(f"[ERROR] {e}")
        return build_response(500, {
            "error": "Internal server error",
            "message": str(e),
        })
