# Basic example as a Terragrunt unit: a REGIONAL REST API with one stage and no custom domain.
# Same inputs as examples/terraform/basic.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=1.5.0"
}

inputs = {
  api_name           = "terragrunt-basic-example"
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${get_terragrunt_dir()}/openapi.yaml")

  stage_names           = ["dev"]
  cache_cluster_enabled = false # the module turns on a cache cluster (billed hourly) unless told not to

  log_group_name    = "/aws/apigateway/terragrunt-basic-example"
  access_log_format = jsonencode({ requestId = "$context.requestId", ip = "$context.identity.sourceIp", status = "$context.status" })

  # A role API Gateway can use to write CloudWatch logs, for example from an IAM unit through a
  # dependency block. The module sets it as the region's API Gateway logging role.
  cloudwatch_role_arn = "arn:aws:iam::111111111111:role/apigateway-cloudwatch"

  # The module creates a resource policy unless told not to; this public API does not need one.
  create_rest_api_policy = false
}
