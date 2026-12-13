# Releases example: named deployments that are kept, so a stage can be promoted to the release another stage
# tested, or rolled back to an earlier one, without redeploying. See README.md for a walkthrough.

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
  default     = "releases-example"
}

variable "message" {
  description = "What GET /hello returns. Change it to stand in for a change to the API."
  type        = string
  default     = "v1"
}

variable "releases" {
  description = "Releases to keep. Add a name in the same apply as a change to the API."
  type        = list(string)
  default     = ["v1"]
}

variable "stage_releases" {
  description = "The release each stage serves."
  type        = map(string)
  default     = { dev = "v1", prod = "v1" }
}

module "api_gateway" {
  source = "../../../"

  api_name           = var.name
  endpoint_type      = "REGIONAL"
  openapi_definition = templatefile("${path.module}/openapi.yaml", { message = var.message })

  releases = var.releases
  stages = {
    for name in ["dev", "prod"] : name => { release = var.stage_releases[name] }
  }
}

output "invoke_urls" {
  description = "Call GET <url>/hello on each stage."
  value       = { for name, stage in module.api_gateway.stages : name => stage.invoke_url }
}

output "release_deployment_ids" {
  description = "The deployment kept for each release."
  value       = module.api_gateway.release_deployment_ids
}
