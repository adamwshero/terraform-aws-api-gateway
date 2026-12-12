# Private example: a PRIVATE REST API that only accepts requests arriving through one interface VPC
# endpoint for execute-api. The resource policy is what lets callers in; a PRIVATE API cannot be
# deployed without one, and the module creates the policy before the deployment.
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
  default     = "private-example"
}

variable "vpc_endpoint_id" {
  description = "ID of an interface VPC endpoint for execute-api (com.amazonaws.<region>.execute-api) in the VPC that calls the API."
  type        = string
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
  endpoint_type      = "PRIVATE"
  put_rest_api_mode  = "merge"
  openapi_definition = file("${path.module}/openapi.yaml")

  redeploy_on_every_apply = false
  stage_names             = ["dev"]
  cache_cluster_enabled   = false

  log_group_name      = "/aws/apigateway/${var.name}"
  access_log_format   = jsonencode({ requestId = "$context.requestId", vpce = "$context.identity.vpceId", status = "$context.status" })
  cloudwatch_role_arn = var.cloudwatch_role_arn != null ? var.cloudwatch_role_arn : aws_iam_role.cloudwatch[0].arn

  # Only requests that come through the VPC endpoint are allowed.
  rest_api_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = "*"
      Action    = "execute-api:Invoke"
      Resource  = "execute-api:/*"
      Condition = { StringEquals = { "aws:SourceVpce" = var.vpc_endpoint_id } }
    }]
  })

  # API Gateway checks the role's permissions when the account setting is applied.
  depends_on = [aws_iam_role_policy_attachment.cloudwatch]
}

output "invoke_url" {
  description = "Call GET <invoke_url>/hello from inside the VPC (with private DNS enabled on the VPC endpoint)."
  value       = module.api_gateway.api_gateway_rest_api_stage_invoke_url
}
