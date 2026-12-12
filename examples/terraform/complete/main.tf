# Complete example: two stages (dev, prod) with method settings, a usage plan and API key, a model,
# a resource policy, WAF, X-Ray, access logging and redeploys only when the API changes.
# Custom domains and the canary are behind variables that default to off.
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
  default     = "complete-example"
}

variable "cloudwatch_role_arn" {
  description = "An existing role API Gateway can use to write CloudWatch logs. When null, one is created."
  type        = string
  default     = null
}

variable "domain_names" {
  description = "Custom domain names, one per stage in order (dev, prod). Leave empty to use the default execute-api URLs."
  type        = list(string)
  default     = []
}

variable "certificate_arn" {
  description = "ACM certificate in the same region that covers every name in domain_names."
  type        = string
  default     = null
}

variable "enable_canary" {
  description = "Send 10% of each stage's requests to the canary, which sees the overridden stage variables."
  type        = bool
  default     = false
}

locals {
  tags = { example = var.name }
}

resource "aws_iam_role" "cloudwatch" {
  count = var.cloudwatch_role_arn == null ? 1 : 0

  name = "${var.name}-cloudwatch"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "apigateway.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "cloudwatch" {
  count = var.cloudwatch_role_arn == null ? 1 : 0

  role       = aws_iam_role.cloudwatch[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonAPIGatewayPushToCloudWatchLogs"
}

# Blocks any single IP that sends more than 1,000 requests in 5 minutes.
resource "aws_wafv2_web_acl" "this" {
  name  = "${var.name}-waf"
  scope = "REGIONAL"

  default_action {
    allow {}
  }

  rule {
    name     = "rate-limit"
    priority = 1

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = 1000
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "${var.name}-rate-limit"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "${var.name}-waf"
    sampled_requests_enabled   = true
  }

  tags = local.tags
}

module "api_gateway" {
  source = "../../../"

  api_name           = var.name
  description        = "Complete example API."
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${path.module}/openapi.yaml")

  # Redeploy only when the API changes, so a plan with no changes is clean.
  redeploy_on_every_apply = false

  # Stages
  stage_names           = ["dev", "prod"]
  stage_description     = "Complete example stage"
  stage_variables       = { environment = var.name }
  cache_cluster_enabled = false # set to true (and cache_cluster_size) for a cache cluster, billed hourly
  xray_tracing_enabled  = true

  # Access logging
  log_group_name              = "/aws/apigateway/${var.name}"
  log_group_retention_in_days = 30
  access_log_format = jsonencode({
    requestId = "$context.requestId", ip = "$context.identity.sourceIp", method = "$context.httpMethod",
    path      = "$context.resourcePath", status = "$context.status", latency = "$context.responseLatency"
  })
  cloudwatch_role_arn = var.cloudwatch_role_arn != null ? var.cloudwatch_role_arn : aws_iam_role.cloudwatch[0].arn

  # Per-stage method settings, keyed "<stage> <method path>".
  method_settings = {
    "dev */*" = {
      metrics_enabled = true
      logging_level   = "INFO"
    }
    "prod */*" = {
      metrics_enabled        = true
      logging_level          = "ERROR"
      throttling_burst_limit = 100
      throttling_rate_limit  = 50
    }
  }

  # A model for request or response validation.
  models = {
    Order = {
      content_type = "application/json"
      description  = "An order."
      schema = jsonencode({
        "$schema" = "http://json-schema.org/draft-04/schema#"
        type      = "object"
        properties = {
          id    = { type = "string" }
          total = { type = "number" }
        }
      })
    }
  }

  # Resource policy. "execute-api:/*" means every method of this API.
  rest_api_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "execute-api:/*" }]
  })

  # WAF on every stage.
  enable_waf = true
  waf_acl    = aws_wafv2_web_acl.this.arn

  # Usage plan with one API key, for the /orders path.
  create_usage_plan = true
  enable_api_key    = true
  usage_plans = [{
    name         = "${var.name}-partners"
    description  = "Partner usage plan"
    burst_limit  = 20
    rate_limit   = 10
    quota_limit  = 10000
    quota_offset = 0
    quota_period = "MONTH"
    stages       = ["dev", "prod"]
  }]
  api_keys = [{
    name       = "${var.name}-partner"
    key_type   = "API_KEY"
    usage_plan = "${var.name}-partners"
  }]

  # Custom domains (optional): one per stage, mapped at the root of the domain.
  create_api_domain_name = length(var.domain_names) > 0
  domain_names           = var.domain_names
  certificate_type       = "ACM"
  domain_certificate_arn = var.certificate_arn

  # Canary (optional): the same deployment, with overridden stage variables for a share of requests.
  enable_canary            = var.enable_canary
  percent_traffic          = 10
  stage_variable_overrides = { environment = "${var.name}-canary" }

  tags = local.tags

  # API Gateway checks the role's permissions when the account setting is applied.
  depends_on = [aws_iam_role_policy_attachment.cloudwatch]
}

output "rest_api_id" {
  value = module.api_gateway.api_gateway_rest_api_id
}

output "invoke_urls" {
  description = "Call GET <url>/hello, or GET <url>/orders with an x-api-key header."
  value = {
    for stage in ["dev", "prod"] : stage => "https://${module.api_gateway.api_gateway_rest_api_id}.execute-api.${var.region}.amazonaws.com/${stage}"
  }
}

output "custom_domains" {
  description = "The domain names created for the REGIONAL ACM case, including regional_domain_name and regional_zone_id for DNS alias records."
  value       = module.api_gateway.aws_api_gateway_domain_name
  sensitive   = true
}
