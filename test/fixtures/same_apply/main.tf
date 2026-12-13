# Inputs that come from resources created in the same apply (a web ACL, a VPC endpoint, a log destination)
# are unknown while planning. The module must still plan: nothing it uses for count or for_each may depend on
# them. terraform_data stands in for those resources.

terraform {
  required_providers {
    aws = { source = "hashicorp/aws" }
  }
}

resource "terraform_data" "web_acl" {}
resource "terraform_data" "vpc_endpoint" {}
resource "terraform_data" "log_destination" {}

module "api" {
  source = "../../.."

  api_name           = "same-apply"
  endpoint_type      = "REGIONAL"
  openapi_definition = "openapi: 3.0.1\ninfo:\n  title: same-apply\n  version: \"1.0\"\npaths: {}\n"

  rest_api_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = "*"
      Action    = "execute-api:Invoke"
      Resource  = "execute-api:/*"
      Condition = { StringEquals = { "aws:SourceVpce" = terraform_data.vpc_endpoint.id } }
    }]
  })

  stages = {
    dev = {
      waf                            = { web_acl_arn = terraform_data.web_acl.id }
      method_settings                = { "*/*" = { logging_level = "INFO" } }
      execution_log_destination_arns = [terraform_data.log_destination.id]
      domain_mappings                = [{ domain_name = "private.example.com" }]
    }
  }

  domain_names = {
    "private.example.com" = {
      endpoint_type    = "PRIVATE"
      certificate_arn  = "arn:aws:acm:us-east-1:111111111111:certificate/p"
      policy           = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
      vpc_endpoint_ids = [terraform_data.vpc_endpoint.id]
    }
  }
}

output "stage_names" {
  value = keys(module.api.stages)
}
