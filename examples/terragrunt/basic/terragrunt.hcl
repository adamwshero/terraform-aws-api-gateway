# Basic example as a Terragrunt unit: a REGIONAL REST API with one stage and no custom domain.
# Same inputs as examples/terraform/basic.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=2.0.0"
}

inputs = {
  api_name           = "terragrunt-basic-example"
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${get_terragrunt_dir()}/openapi.yaml")

  stages = {
    dev = {}
  }
}
