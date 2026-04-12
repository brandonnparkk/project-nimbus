variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-west-2"
}

variable "environment" {
  description = "Deployment environment (dev, staging, prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be dev, staging, or prod."
  }
}

variable "project_name" {
  description = "Project name used for resource naming and tagging"
  type        = string
  default     = "nimbus"
}

variable "alert_email" {
  description = "Email address for SNS alert notifications"
  type        = string
  sensitive   = true
}

# Locals - consistent naming and shared values
locals {
  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = {
    Owner = "portfolio"
  }
}