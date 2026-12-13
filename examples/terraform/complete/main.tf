# Complete example: two stages (dev, prod) with their own settings, a usage plan and API key, a model, a
# resource policy, WAF, X-Ray, dual-stack (IPv4 and IPv6) and redeploys only when the API changes.
# Behind variables that default to off: a custom domain with a routing rule, the canary, and logging
# (access logs, execution logs, and prod's execution logs delivered to a log group of your own).
#
# Logging needs the region's API Gateway logging role (an account setting shared by every API in the region).
# If the region already has one, set enable_logging = true. If not, also set manage_account_settings = true:
# the module then sets the region's role to cloudwatch_role_arn, or to a role this example creates.

terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.53.0"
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

variable "domain_name" {
  description = "A custom domain name for the API: prod at the root, dev at /dev, and requests with the header x-environment: dev go to dev. Leave null to use the default execute-api URLs."
  type        = string
  default     = null
}

variable "certificate_arn" {
  description = "ACM certificate in the same region that covers domain_name."
  type        = string
  default     = null
}

variable "enable_canary" {
  description = "Send 10% of prod's requests to the canary, which sees the overridden stage variables."
  type        = bool
  default     = false
}

variable "enable_logging" {
  description = "Turn on access logs, execution logs, and delivery of prod's execution logs to a log group created here. Needs the region's API Gateway logging role (see manage_account_settings)."
  type        = bool
  default     = false
}

variable "manage_account_settings" {
  description = "Set the region's API Gateway logging role (shared by every API in the region) to cloudwatch_role_arn, or to a role created here."
  type        = bool
  default     = false
}

variable "cloudwatch_role_arn" {
  description = "An existing role API Gateway can use to write CloudWatch logs, used with manage_account_settings. When null, one is created."
  type        = string
  default     = null
}

locals {
  tags        = { example = var.name }
  create_role = var.manage_account_settings && var.cloudwatch_role_arn == null
}

resource "aws_iam_role" "cloudwatch" {
  count = local.create_role ? 1 : 0

  name = "${var.name}-cloudwatch"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "apigateway.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
  tags = local.tags
}

resource "aws_iam_role_policy_attachment" "cloudwatch" {
  count = local.create_role ? 1 : 0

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

# Where prod's execution logs are also delivered (up to 1 MB per event; API Gateway keeps its own log group too).
resource "aws_cloudwatch_log_group" "execution" {
  count = var.enable_logging ? 1 : 0

  name              = "/aws/apigateway/${var.name}-execution"
  retention_in_days = 30
  tags              = local.tags
}

resource "aws_cloudwatch_log_delivery_destination" "execution" {
  count = var.enable_logging ? 1 : 0

  name = "${var.name}-execution"

  delivery_destination_configuration {
    destination_resource_arn = aws_cloudwatch_log_group.execution[0].arn
  }

  tags = local.tags
}

module "api_gateway" {
  source = "../../../"

  api_name           = var.name
  description        = "Complete example API."
  endpoint_type      = "REGIONAL"
  ip_address_type    = "dualstack"
  openapi_definition = file("${path.module}/openapi.yaml")

  # Compress responses of 1 KB or more.
  minimum_compression_size = 1024

  stages = {
    dev = {
      description          = "Development"
      variables            = { environment = "dev" }
      xray_tracing_enabled = true
      method_settings = {
        "*/*" = { metrics_enabled = true, logging_level = var.enable_logging ? "INFO" : "OFF" }
      }
      domain_mappings = var.domain_name == null ? [] : [{ domain_name = var.domain_name, base_path = "dev" }]
    }

    prod = {
      description          = "Production"
      variables            = { environment = "prod" }
      xray_tracing_enabled = true
      waf                  = { web_acl_arn = aws_wafv2_web_acl.this.arn }
      method_settings = {
        "*/*"        = { metrics_enabled = true, logging_level = var.enable_logging ? "ERROR" : "OFF", throttling_burst_limit = 100, throttling_rate_limit = 50 }
        "orders/GET" = { throttling_burst_limit = 20, throttling_rate_limit = 10 }
      }
      domain_mappings                = var.domain_name == null ? [] : [{ domain_name = var.domain_name }]
      execution_log_destination_arns = var.enable_logging ? [aws_cloudwatch_log_delivery_destination.execution[0].arn] : []
      canary                         = var.enable_canary ? { percent_traffic = 10, stage_variable_overrides = { environment = "prod-canary" } } : null
    }
  }

  # Access logs for every stage.
  access_log_format = var.enable_logging ? jsonencode({
    requestId = "$context.requestId", ip = "$context.identity.sourceIp", method = "$context.httpMethod",
    path      = "$context.resourcePath", status = "$context.status", latency = "$context.responseLatency"
  }) : null
  log_group_name              = "/aws/apigateway/${var.name}"
  log_group_retention_in_days = 30

  # The region's logging role, only when asked (it is shared by every API in the region).
  manage_account_settings = var.manage_account_settings
  cloudwatch_role_arn     = var.cloudwatch_role_arn != null ? var.cloudwatch_role_arn : try(aws_iam_role.cloudwatch[0].arn, null)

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

  # Usage plan with one API key for the /orders path, and a tighter limit on prod's GET /orders.
  usage_plans = [{
    name         = "${var.name}-partners"
    description  = "Partner usage plan"
    stages       = ["dev", "prod"]
    burst_limit  = 20
    rate_limit   = 10
    quota_limit  = 10000
    quota_period = "MONTH"
    method_throttles = {
      "prod /orders/GET" = { burst_limit = 5, rate_limit = 2 }
    }
  }]
  api_keys = [{
    name       = "${var.name}-partner"
    usage_plan = "${var.name}-partners"
  }]

  # Custom domain (optional): prod at the root, dev at /dev, and a rule that sends requests with the header
  # x-environment: dev to dev, before the base path mappings are looked at.
  domain_names = var.domain_name == null ? {} : {
    (var.domain_name) = {
      certificate_arn = var.certificate_arn
      security_policy = "TLS_1_2"
      ip_address_type = "dualstack"
      routing_mode    = "ROUTING_RULE_THEN_BASE_PATH_MAPPING"
    }
  }
  routing_rules = var.domain_name == null ? {} : {
    dev-by-header = {
      domain_name = var.domain_name
      priority    = 10
      stage       = "dev"
      headers     = [{ header = "x-environment", value_glob = "dev" }]
    }
  }

  tags = local.tags

  # API Gateway checks the role's permissions when the account setting is applied.
  depends_on = [aws_iam_role_policy_attachment.cloudwatch]
}

output "invoke_urls" {
  description = "Call GET <url>/hello, or GET <url>/orders with an x-api-key header."
  value       = { for name, stage in module.api_gateway.stages : name => stage.invoke_url }
}

output "api_key" {
  description = "The partner API key (terraform output -raw api_key)."
  value       = module.api_gateway.api_key_values["${var.name}-partner"]
  sensitive   = true
}

output "custom_domain_target" {
  description = "Create a DNS alias (A and AAAA) record for domain_name that points to this target."
  value       = var.domain_name == null ? null : module.api_gateway.domain_names[var.domain_name]
}
