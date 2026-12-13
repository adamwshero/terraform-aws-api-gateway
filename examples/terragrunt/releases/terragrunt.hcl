# Releases example as a Terragrunt unit: named deployments that are kept, so a stage can be promoted to the
# release another stage tested, or rolled back, without redeploying. Same inputs as examples/terraform/releases.
#
# To release: change the API and add a release name in the same apply, then point dev at it. To promote, point
# prod at it. To roll back, point a stage at an earlier release.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=2.0.0"
}

locals {
  message = "v1"
}

inputs = {
  api_name           = "terragrunt-releases-example"
  endpoint_type      = "REGIONAL"
  openapi_definition = templatefile("${get_terragrunt_dir()}/openapi.yaml", { message = local.message })

  releases = ["v1"]
  stages = {
    dev  = { release = "v1" }
    prod = { release = "v1" }
  }
}
