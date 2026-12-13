# Releases example as a Terragrunt unit (1.6.0+): named deployments that are kept, so a stage can be
# promoted to the release another stage tested, or rolled back to an earlier one, without redeploying.
# Same inputs as examples/terraform/releases; see its README for the walkthrough.
#
# To release: change the API (here, local.message) and add a name to local.releases in the same apply.
# To promote or roll back: change local.stage_releases only.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=1.6.0"
}

locals {
  message        = "v1"
  releases       = ["v1"]
  stage_releases = { dev = "v1", prod = "v1" }
}

inputs = {
  api_name           = "terragrunt-releases-example"
  endpoint_type      = "REGIONAL"
  openapi_definition = templatefile("${get_terragrunt_dir()}/openapi.yaml", { message = local.message })

  stage_names           = ["dev", "prod"]
  cache_cluster_enabled = false

  releases       = local.releases
  stage_releases = local.stage_releases

  log_group_name      = "/aws/apigateway/terragrunt-releases-example"
  access_log_format   = jsonencode({ requestId = "$context.requestId", status = "$context.status" })
  cloudwatch_role_arn = "arn:aws:iam::111111111111:role/apigateway-cloudwatch"

  create_rest_api_policy = false
}
