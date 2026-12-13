# Private example: a PRIVATE REST API that only accepts requests arriving through one interface VPC endpoint
# for execute-api. The resource policy is what lets callers in; a PRIVATE API cannot be deployed without one,
# and the module creates the policy before the deployment.
#
# Optionally, a private custom domain name (for example api.internal.example.com) that the same VPC endpoint
# can reach, with its own policy and a VPC endpoint association.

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
  description = "AWS region to deploy to."
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Name for the API."
  type        = string
  default     = "private-example"
}

variable "vpc_endpoint_id" {
  description = "An interface VPC endpoint for execute-api (com.amazonaws.<region>.execute-api) in your VPC."
  type        = string
}

variable "private_domain_name" {
  description = "A private custom domain name for the API, reachable through vpc_endpoint_id. Leave null for none."
  type        = string
  default     = null
}

variable "certificate_arn" {
  description = "ACM certificate in the same region that covers private_domain_name."
  type        = string
  default     = null
}

module "api_gateway" {
  source = "../../../"

  api_name           = var.name
  endpoint_type      = "PRIVATE"
  put_rest_api_mode  = "merge"
  openapi_definition = file("${path.module}/openapi.yaml")

  stages = {
    dev = {
      domain_mappings = var.private_domain_name == null ? [] : [{ domain_name = var.private_domain_name }]
    }
  }

  # Only requests that come through the VPC endpoint are allowed.
  rest_api_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = "*"
      Action    = "execute-api:Invoke"
      Resource  = "execute-api:/*"
      Condition = { StringEquals = { "aws:SourceVpce" = var.vpc_endpoint_id } }
    }]
  })

  # Private custom domain (optional): its policy lets the VPC endpoint call it, and the association connects them.
  domain_names = var.private_domain_name == null ? {} : {
    (var.private_domain_name) = {
      certificate_arn  = var.certificate_arn
      vpc_endpoint_ids = [var.vpc_endpoint_id]
      policy = jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect    = "Allow"
          Principal = "*"
          Action    = "execute-api:Invoke"
          Resource  = "execute-api:/*"
          Condition = { StringEquals = { "aws:SourceVpce" = var.vpc_endpoint_id } }
        }]
      })
    }
  }
}

output "invoke_url" {
  description = "Call GET <invoke_url>/hello from inside the VPC (with private DNS on the VPC endpoint)."
  value       = module.api_gateway.stages["dev"].invoke_url
}

output "private_domain" {
  description = "The private custom domain's ARN and domain_name_id."
  value       = var.private_domain_name == null ? null : module.api_gateway.domain_names[var.private_domain_name]
}
