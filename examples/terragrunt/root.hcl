# Root configuration shared by every unit below this folder.
#
# Terragrunt 1.x runs OpenTofu (tofu) by default. To run Terraform, set TG_TF_PATH=terraform
# (or pass --tf-path terraform).

locals {
  region = "us-east-1"
}

# Writes the AWS provider configuration into each unit.
generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<EOF
provider "aws" {
  region = "${local.region}"
}
EOF
}

# Keep state in S3 (adjust the bucket and region, then uncomment).
# remote_state {
#   backend = "s3"
#   generate = {
#     path      = "backend.tf"
#     if_exists = "overwrite_terragrunt"
#   }
#   config = {
#     bucket       = "my-terraform-state"
#     key          = "${path_relative_to_include()}/terraform.tfstate"
#     region       = "us-east-1"
#     encrypt      = true
#     use_lockfile = true
#   }
# }
