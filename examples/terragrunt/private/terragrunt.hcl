# Private example as a Terragrunt unit: a PRIVATE REST API that only accepts requests arriving through one
# interface VPC endpoint for execute-api. Same inputs as examples/terraform/private.
#
# The VPC endpoint comes from outside this unit. In a real layout it would come from another unit:
#
#   dependency "vpc" {
#     config_path = "../vpc"
#   }
#   ...
#   vpc_endpoint_id = dependency.vpc.outputs.execute_api_endpoint_id

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=2.0.0"
}

locals {
  vpc_endpoint_id = "vpce-0123456789abcdef0"
}

inputs = {
  api_name           = "terragrunt-private-example"
  endpoint_type      = "PRIVATE"
  put_rest_api_mode  = "merge"
  openapi_definition = file("${get_terragrunt_dir()}/openapi.yaml")

  stages = {
    dev = {}
  }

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
