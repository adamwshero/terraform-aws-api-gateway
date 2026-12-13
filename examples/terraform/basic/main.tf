# Basic example: a REGIONAL REST API with one stage and no custom domain.
# `terraform init && terraform apply` works as written. It leaves the region's API Gateway account settings
# alone, so it needs no logging role.

terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.60.0"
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
  default     = "basic-example"
}

module "api_gateway" {
  source = "../../../"

  api_name           = var.name
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${path.module}/openapi.yaml")

  stages = {
    dev = {}
  }
}

output "invoke_url" {
  description = "Call GET <invoke_url>/hello."
  value       = module.api_gateway.stages["dev"].invoke_url
}
