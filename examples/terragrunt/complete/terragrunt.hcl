# Complete example as a Terragrunt unit: two stages (dev, prod) with method settings, a usage plan
# and API key, a model, a resource policy, WAF, X-Ray, access logging and redeploys only when the API
# changes. Same inputs as examples/terraform/complete.
#
# The CloudWatch role, the WAF web ACL and the certificate come from outside this unit. In a real
# layout they would come from other units through dependency blocks, for example:
#
#   dependency "waf" {
#     config_path = "../waf"
#   }
#   ...
#   waf_acl = dependency.waf.outputs.web_acl_arn

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=1.5.0"
}

inputs = {
  api_name           = "terragrunt-complete-example"
  description        = "Complete example API."
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${get_terragrunt_dir()}/openapi.yaml")

  # Redeploy only when the API changes, so a plan with no changes is clean.
  redeploy_on_every_apply = false

  # Stages
  stage_names           = ["dev", "prod"]
  stage_description     = "Complete example stage"
  stage_variables       = { environment = "terragrunt-complete-example" }
  cache_cluster_enabled = false
  xray_tracing_enabled  = true

  # Access logging
  log_group_name              = "/aws/apigateway/terragrunt-complete-example"
  log_group_retention_in_days = 30
  access_log_format = jsonencode({
    requestId = "$context.requestId", ip = "$context.identity.sourceIp", method = "$context.httpMethod",
    path      = "$context.resourcePath", status = "$context.status", latency = "$context.responseLatency"
  })
  cloudwatch_role_arn = "arn:aws:iam::111111111111:role/apigateway-cloudwatch"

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
  waf_acl    = "arn:aws:wafv2:us-east-1:111111111111:regional/webacl/example/11111111-1111-1111-1111-111111111111"

  # Usage plan with one API key, for the /orders path.
  create_usage_plan = true
  enable_api_key    = true
  usage_plans = [{
    name         = "terragrunt-complete-example-partners"
    description  = "Partner usage plan"
    burst_limit  = 20
    rate_limit   = 10
    quota_limit  = 10000
    quota_offset = 0
    quota_period = "MONTH"
    stages       = ["dev", "prod"]
  }]
  api_keys = [{
    name       = "terragrunt-complete-example-partner"
    key_type   = "API_KEY"
    usage_plan = "terragrunt-complete-example-partners"
  }]

  # Custom domains (optional): one per stage, in stage order, and an ACM certificate that covers them.
  # create_api_domain_name = true
  # domain_names           = ["api-dev.example.com", "api.example.com"]
  # certificate_type       = "ACM"
  # domain_certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/..."

  # Canary (optional): the same deployment, with overridden stage variables for a share of requests.
  enable_canary            = false
  percent_traffic          = 10
  stage_variable_overrides = { environment = "terragrunt-complete-example-canary" }

  tags = { example = "terragrunt-complete" }
}
