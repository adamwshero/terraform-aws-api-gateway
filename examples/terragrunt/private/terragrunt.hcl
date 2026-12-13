# Private example as a Terragrunt unit: a PRIVATE REST API that only accepts requests arriving
# through one interface VPC endpoint for execute-api. Same inputs as examples/terraform/private.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=1.6.0"
}

locals {
  # An interface VPC endpoint for com.amazonaws.<region>.execute-api in the VPC that calls the API.
  vpc_endpoint_id = "vpce-0123456789abcdef0"
}

inputs = {
  api_name           = "terragrunt-private-example"
  endpoint_type      = "PRIVATE"
  put_rest_api_mode  = "merge"
  openapi_definition = file("${get_terragrunt_dir()}/openapi.yaml")

  redeploy_on_every_apply = false
  stage_names             = ["dev"]
  cache_cluster_enabled   = false

  log_group_name      = "/aws/apigateway/terragrunt-private-example"
  access_log_format   = jsonencode({ requestId = "$context.requestId", vpce = "$context.identity.vpceId", status = "$context.status" })
  cloudwatch_role_arn = "arn:aws:iam::111111111111:role/apigateway-cloudwatch"

  # Only requests that come through the VPC endpoint are allowed.
  rest_api_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = "*"
      Action    = "execute-api:Invoke"
      Resource  = "execute-api:/*"
      Condition = { StringEquals = { "aws:SourceVpce" = local.vpc_endpoint_id } }
    }]
  })
}
