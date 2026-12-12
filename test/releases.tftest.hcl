# Unit tests for named releases (releases, stage_releases, canary_release), with a mocked AWS provider.
# The apply runs give every mocked deployment its own random id, so the tests can check which one a stage serves.

mock_provider "aws" {
  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111111111111:log-group:unit-test"
    }
  }
}

variables {
  api_name           = "unit-test-api"
  openapi_definition = <<-EOT
    openapi: 3.0.1
    info:
      title: unit-test-api
      version: "1.0"
    paths: {}
  EOT
  access_log_format  = "{\"requestId\":\"$context.requestId\"}"
  stage_names        = ["dev", "prod"]
  rest_api_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "execute-api:/*" }]
  })
}

# Releases are opt-in: without them, nothing about deployments may change.
run "without_releases_each_stage_keeps_its_own_deployment" {
  command = plan

  assert {
    condition     = length(aws_api_gateway_deployment.release) == 0 && length(aws_api_gateway_deployment.this) == 2
    error_message = "Without releases there must be no release deployments and one deployment per stage."
  }
}

# Each stage must serve exactly the release named for it, so prod can stay on an older release
# (rollback) or move to the one dev tested (promotion). No per-stage deployments may remain.
run "each_stage_serves_its_named_release" {
  command = apply

  variables {
    releases       = ["r1", "r2"]
    stage_releases = { dev = "r2", prod = "r1" }
  }

  assert {
    condition     = length(aws_api_gateway_deployment.release) == 2 && length(aws_api_gateway_deployment.this) == 0
    error_message = "Release mode must keep one deployment per release and none per stage."
  }

  assert {
    condition     = aws_api_gateway_stage.this[0].deployment_id == aws_api_gateway_deployment.release["r2"].id
    error_message = "dev must serve release r2."
  }

  assert {
    condition     = aws_api_gateway_stage.this[1].deployment_id == aws_api_gateway_deployment.release["r1"].id
    error_message = "prod must serve release r1."
  }
}

# Without canary_release the canary keeps the 1.5.x behaviour: the stage's own deployment.
run "canary_defaults_to_the_stage_release" {
  command = apply

  variables {
    releases        = ["r1", "r2"]
    stage_releases  = { dev = "r1", prod = "r1" }
    enable_canary   = true
    percent_traffic = 10
  }

  assert {
    condition     = aws_api_gateway_stage.this[0].canary_settings[0].deployment_id == aws_api_gateway_deployment.release["r1"].id
    error_message = "Without canary_release the canary must use the stage's release."
  }
}

# With canary_release the canary share goes to another release: a canary of a new API definition.
run "canary_release_sends_the_canary_share_to_another_release" {
  command = apply

  variables {
    releases        = ["r1", "r2"]
    stage_releases  = { dev = "r1", prod = "r1" }
    enable_canary   = true
    percent_traffic = 10
    canary_release  = "r2"
  }

  assert {
    condition     = aws_api_gateway_stage.this[0].deployment_id == aws_api_gateway_deployment.release["r1"].id
    error_message = "The stage itself must keep serving r1."
  }

  assert {
    condition     = aws_api_gateway_stage.this[0].canary_settings[0].deployment_id == aws_api_gateway_deployment.release["r2"].id
    error_message = "The canary share must go to r2."
  }
}
