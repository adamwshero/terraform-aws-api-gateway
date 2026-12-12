# Releases example (1.6.0+): named deployments that are kept, so a stage can be promoted to the
# release another stage tested, or rolled back to an earlier one, without redeploying.
# See README.md for a walkthrough.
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
  default     = "releases-example"
}

variable "cloudwatch_role_arn" {
  description = "An existing role API Gateway can use to write CloudWatch logs. When null, one is created."
  type        = string
  default     = null
}

variable "message" {
  description = "What GET /hello returns. Change it to stand in for a change to the API."
  type        = string
  default     = "v1"
}

variable "releases" {
  description = "Releases to keep. Add a name in the same apply as a change to the API."
  type        = list(string)
  default     = ["v1"]
}

variable "stage_releases" {
  description = "The release each stage serves."
  type        = map(string)
  default     = { dev = "v1", prod = "v1" }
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
  openapi_definition = templatefile("${path.module}/openapi.yaml", { message = var.message })

  stage_names           = ["dev", "prod"]
  cache_cluster_enabled = false

  releases       = var.releases
  stage_releases = var.stage_releases

  log_group_name      = "/aws/apigateway/${var.name}"
  access_log_format   = jsonencode({ requestId = "$context.requestId", status = "$context.status" })
  cloudwatch_role_arn = var.cloudwatch_role_arn != null ? var.cloudwatch_role_arn : aws_iam_role.cloudwatch[0].arn

  create_rest_api_policy = false

  # API Gateway checks the role's permissions when the account setting is applied.
  depends_on = [aws_iam_role_policy_attachment.cloudwatch]
}

output "invoke_urls" {
  description = "Call GET <url>/hello on each stage."
  value = {
    for stage in ["dev", "prod"] : stage => "https://${module.api_gateway.api_gateway_rest_api_id}.execute-api.${var.region}.amazonaws.com/${stage}"
  }
}
