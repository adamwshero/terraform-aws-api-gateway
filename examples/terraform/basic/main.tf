# Basic example: a REGIONAL REST API with one stage and no custom domain.
# It creates everything it needs, so `terraform init && terraform apply` works as written.
#
# Note: the module manages the region's API Gateway account settings (aws_api_gateway_account).
# Applying it sets the region's CloudWatch logging role to cloudwatch_role_arn (or the role created
# below), replacing any role already set there.

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.75.0, < 6.0.0"
    }
  }
}

provider "aws" {
  region = var.region
}

variable "region" {
  description = "AWS region to deploy to."
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Name for the API and the resources created with it."
  type        = string
  default     = "basic-example"
}

variable "cloudwatch_role_arn" {
  description = "An existing role API Gateway can use to write CloudWatch logs. When null, one is created."
  type        = string
  default     = null
}

resource "aws_iam_role" "cloudwatch" {
  count = var.cloudwatch_role_arn == null ? 1 : 0

  name = "${var.name}-cloudwatch"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "apigateway.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy_attachment" "cloudwatch" {
  count = var.cloudwatch_role_arn == null ? 1 : 0

  role       = aws_iam_role.cloudwatch[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
}

module "api_gateway" {
  source = "../../../"

  api_name           = var.name
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${path.module}/openapi.yaml")

  stage_names           = ["dev"]
  cache_cluster_enabled = false # the module turns on a cache cluster (billed hourly) unless told not to

  log_group_name      = "/aws/apigateway/${var.name}"
  access_log_format   = jsonencode({ requestId = "$context.requestId", ip = "$context.identity.sourceIp", status = "$context.status" })
  cloudwatch_role_arn = var.cloudwatch_role_arn != null ? var.cloudwatch_role_arn : aws_iam_role.cloudwatch[0].arn

  # The module creates a resource policy unless told not to; this public API does not need one.
  create_rest_api_policy = false

  # API Gateway checks the role's permissions when the account setting is applied.
  depends_on = [aws_iam_role_policy_attachment.cloudwatch]
}

output "invoke_url" {
  description = "Call GET <invoke_url>/hello."
  value       = module.api_gateway.api_gateway_rest_api_stage_invoke_url
}
