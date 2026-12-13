# AgentCore example: a REGIONAL REST API whose prod stage AI agents can use as MCP tools, through an
# Amazon Bedrock AgentCore gateway.
#
# - The gateway (created here) accepts MCP requests signed with AWS IAM credentials (SigV4).
# - The module adds the prod stage to the gateway as a target. AgentCore reads the stage's OpenAPI export and
#   offers the operations selected by tool_filters as tools, named after their operationId.
# - The API's methods use IAM authorization; the gateway signs its calls with its role, which may invoke only
#   this API's prod stage.
#
# AgentCore must be available in the region (for example us-east-1). The API must be REGIONAL or EDGE (not
# PRIVATE) and in the same account and region as the gateway.

terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.53.0"
    }
  }
}

provider "aws" {
  region = var.region
}

variable "region" {
  description = "AWS region to deploy to. AgentCore must be available there."
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Name for the API, the gateway and the resources created with them."
  type        = string
  default     = "agentcore-example"
}

data "aws_caller_identity" "current" {}

# The role the gateway uses to call the API (outbound IAM authorization).
resource "aws_iam_role" "gateway" {
  name = "${var.name}-gateway"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "bedrock-agentcore.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id } }
    }]
  })
}

resource "aws_iam_role_policy" "gateway_invoke" {
  name = "invoke-prod-stage"
  role = aws_iam_role.gateway.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "execute-api:Invoke"
      Resource = "${module.api_gateway.api_gateway_rest_api_execution_arn}/prod/*/*"
    }]
  })
}

# The MCP endpoint agents connect to. AWS_IAM: callers sign their MCP requests with SigV4.
resource "aws_bedrockagentcore_gateway" "this" {
  name            = var.name
  role_arn        = aws_iam_role.gateway.arn
  authorizer_type = "AWS_IAM"
  protocol_type   = "MCP"
}

module "api_gateway" {
  source = "../../../"

  api_name           = var.name
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${path.module}/openapi.yaml")

  stages = {
    prod = {
      mcp_target = {
        gateway_identifier = aws_bedrockagentcore_gateway.this.gateway_id
        description        = "Orders API"

        # Only these operations become tools. Leave out anything an agent should not call.
        tool_filters = [
          { path = "/orders", methods = ["GET", "POST"] },
          { path = "/orders/{orderId}", methods = ["GET"] },
        ]

        # Tool descriptions (AgentCore does not take them from the OpenAPI definition), and a rename.
        tool_overrides = [
          { name = "listOrders", path = "/orders", method = "GET", description = "List the most recent orders, with their totals." },
          { name = "createOrder", path = "/orders", method = "POST", description = "Create an order for an item and a quantity." },
          { name = "get_order", path = "/orders/{orderId}", method = "GET", description = "Get one order, with its total, by order id." },
        ]

        # IAM (the default): the gateway signs requests with its role.
        outbound_auth = "IAM"
      }
    }
  }
}

output "gateway_url" {
  description = "MCP endpoint of the AgentCore gateway. Sign requests with SigV4 for the bedrock-agentcore service."
  value       = aws_bedrockagentcore_gateway.this.gateway_url
}

output "mcp_target_id" {
  description = "AgentCore gateway target id of the prod stage."
  value       = module.api_gateway.mcp_target_ids["prod"]
}

output "invoke_url" {
  description = "The API's own URL (needs SigV4 for the execute-api service)."
  value       = module.api_gateway.stages["prod"].invoke_url
}
