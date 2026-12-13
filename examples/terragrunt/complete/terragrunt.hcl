# Complete example as a Terragrunt unit: two stages (dev, prod) with their own settings, a usage plan and API
# key, a model, a resource policy, WAF on prod, X-Ray, dual-stack and redeploys only when the API changes.
# Same inputs as examples/terraform/complete, with logging, the custom domain and the canary shown commented out.
#
# The WAF web ACL (and the certificate and log destination, when used) come from outside this unit. In a real
# layout they would come from other units through dependency blocks, for example:
#
#   dependency "waf" {
#     config_path = "../waf"
#   }
#   ...
#   waf = { web_acl_arn = dependency.waf.outputs.web_acl_arn }

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=2.0.0"
}

locals {
  name        = "terragrunt-complete-example"
  web_acl_arn = "arn:aws:wafv2:us-east-1:111111111111:regional/webacl/example/11111111-1111-1111-1111-111111111111"
}

inputs = {
  api_name           = local.name
  description        = "Complete example API."
  endpoint_type      = "REGIONAL"
  ip_address_type    = "dualstack"
  openapi_definition = file("${get_terragrunt_dir()}/openapi.yaml")

  minimum_compression_size = 1024

  stages = {
    dev = {
      description          = "Development"
      variables            = { environment = "dev" }
      xray_tracing_enabled = true
      method_settings      = { "*/*" = { metrics_enabled = true } }
      # domain_mappings    = [{ domain_name = "api.example.com", base_path = "dev" }]
    }

    prod = {
      description          = "Production"
      variables            = { environment = "prod" }
      xray_tracing_enabled = true
      waf                  = { web_acl_arn = local.web_acl_arn }
      method_settings = {
        "*/*"        = { metrics_enabled = true, throttling_burst_limit = 100, throttling_rate_limit = 50 }
        "orders/GET" = { throttling_burst_limit = 20, throttling_rate_limit = 10 }
      }
      # domain_mappings = [{ domain_name = "api.example.com" }]
      # canary          = { percent_traffic = 10, stage_variable_overrides = { environment = "prod-canary" } }
    }
  }

  # Logging needs the region's API Gateway logging role. If the region has none, set it here (it is shared by
  # every API in the region):
  # manage_account_settings = true
  # cloudwatch_role_arn     = "arn:aws:iam::111111111111:role/apigateway-cloudwatch"
  # access_log_format       = jsonencode({ requestId = "$context.requestId", status = "$context.status" })
  # log_group_name          = "/aws/apigateway/terragrunt-complete-example"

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

  usage_plans = [{
    name             = "${local.name}-partners"
    description      = "Partner usage plan"
    stages           = ["dev", "prod"]
    burst_limit      = 20
    rate_limit       = 10
    quota_limit      = 10000
    quota_period     = "MONTH"
    method_throttles = { "prod /orders/GET" = { burst_limit = 5, rate_limit = 2 } }
  }]
  api_keys = [{
    name       = "${local.name}-partner"
    usage_plan = "${local.name}-partners"
  }]

  # Custom domain (optional), with a rule that sends requests with x-environment: dev to dev.
  # domain_names = {
  #   "api.example.com" = {
  #     certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/..."
  #     routing_mode    = "ROUTING_RULE_THEN_BASE_PATH_MAPPING"
  #   }
  # }
  # routing_rules = {
  #   dev-by-header = { domain_name = "api.example.com", priority = 10, stage = "dev", headers = [{ header = "x-environment", value_glob = "dev" }] }
  # }

  tags = { example = "terragrunt-complete" }
}
