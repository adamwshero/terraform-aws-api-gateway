# AgentCore example as a Terragrunt unit: the prod stage becomes MCP tools of an existing Amazon Bedrock
# AgentCore gateway. See examples/terraform/agentcore, which also creates the gateway and its role.
#
# The gateway comes from outside this unit. Its role needs execute-api:Invoke on this API's prod stage,
# because the API's methods use IAM authorization. In a real layout the gateway would come from another unit:
#
#   dependency "agentcore" {
#     config_path = "../agentcore-gateway"
#   }
#   ...
#   gateway_identifier = dependency.agentcore.outputs.gateway_id

include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=2.0.0"
}

inputs = {
  api_name           = "terragrunt-agentcore-example"
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${get_terragrunt_dir()}/openapi.yaml")

  stages = {
    prod = {
      mcp_target = {
        gateway_identifier = "example-gateway-id"
        description        = "Orders API"
        tool_filters = [
          { path = "/orders", methods = ["GET", "POST"] },
          { path = "/orders/{orderId}", methods = ["GET"] },
        ]
        outbound_auth = "IAM"
      }
    }
  }
}
