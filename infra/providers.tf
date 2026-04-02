terraform {
    required_version = ">=1.11.0"

    required_providers {
        aws = {
            source = "hashicorp/aws"
            version = "~> 5.0"
        }
        archive = {
            source = "hashicorp/archive"
            version = "~>2.4"
        }
    }
}

data "aws_caller_identity" "current" {}

provider "aws" {
    region = var.aws_region

    default_tags {
        tags = {
            Project = var.project_name
            Environment = var.environment
            ManagedBy = "terraform"
            Repository = "project-nimbus"
        }
    }
}