terraform {
  # 1.7 for the removed blocks in moved.tf.
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source = "hashicorp/aws"
      # 6.53.0 added the newest arguments this module sets (security_policy and endpoint_access_mode on
      # aws_api_gateway_rest_api); 6.58.0 and 6.60.0 fixed REST API and AgentCore gateway target bugs the
      # module would hit. 6.60.0 is also the oldest version applied in AWS in the 2.0.0 tests.
      version = ">= 6.60.0"
    }
  }
}
