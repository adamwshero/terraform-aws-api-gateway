include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "tfr:///adamwshero/api-gateway/aws?version=1.5.0"
}

inputs = {
  api_name           = "terragrunt-example"
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${get_terragrunt_dir()}/openapi.yaml")

  redeploy_on_every_apply = false
  stage_names             = ["dev"]
  cache_cluster_enabled   = false

  log_group_name    = "/aws/apigateway/terragrunt-example"
  access_log_format = jsonencode({ requestId = "$context.requestId", ip = "$context.identity.sourceIp", status = "$context.status" })

  # An existing role API Gateway can use to write CloudWatch logs (for example from an IAM unit
  # through a dependency block). The module sets it as the region's API Gateway logging role.
  cloudwatch_role_arn = "arn:aws:iam::111111111111:role/apigateway-cloudwatch"

  rest_api_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "execute-api:/*" }]
  })

  method_settings = {
    "dev */*" = {
      metrics_enabled = true
      logging_level   = "ERROR"
    }
  }

  create_usage_plan = true
  enable_api_key    = true
  usage_plans = [{
    name         = "terragrunt-example-plan"
    description  = "Example usage plan"
    burst_limit  = 20
    rate_limit   = 10
    quota_limit  = 10000
    quota_offset = 0
    quota_period = "MONTH"
    stages       = ["dev"]
  }]
  api_keys = [{
    name       = "terragrunt-example-key"
    key_type   = "API_KEY"
    usage_plan = "terragrunt-example-plan"
  }]

  tags = { example = "terragrunt" }
}
