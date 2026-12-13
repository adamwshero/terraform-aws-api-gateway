terraform {
  # 1.7 for the removed blocks in moved.tf.
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # 6.53.0 is the first release with every argument this module sets
      # (security_policy and endpoint_access_mode on aws_api_gateway_rest_api).
      version = ">= 6.53.0"
    }
  }
}
