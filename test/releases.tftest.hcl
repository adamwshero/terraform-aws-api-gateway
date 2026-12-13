# Unit tests for named releases (releases, and release and canary.release in stages), with a mocked AWS provider.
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
  stages             = { dev = {}, prod = {} }
}

# Releases are opt-in: without them, the stages share the API's one deployment.
run "without_releases_the_stages_share_one_deployment" {
  command = plan

  assert {
    condition     = length(aws_api_gateway_deployment.release) == 0 && length(aws_api_gateway_deployment.this) == 1
    error_message = "Without releases there must be no release deployments and one deployment for the API."
  }
}

# Each stage must serve exactly the release named for it, so prod can stay on an older release
# (rollback) or move to the one dev tested (promotion). No other deployment may remain.
run "each_stage_serves_its_named_release" {
  command = apply

  variables {
    releases = ["r1", "r2"]
    stages   = { dev = { release = "r2" }, prod = { release = "r1" } }
  }

  assert {
    condition     = length(aws_api_gateway_deployment.release) == 2 && length(aws_api_gateway_deployment.this) == 0
    error_message = "Release mode must keep one deployment per release and no other."
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].deployment_id == aws_api_gateway_deployment.release["r2"].id
    error_message = "dev must serve release r2."
  }

  assert {
    condition     = aws_api_gateway_stage.this["prod"].deployment_id == aws_api_gateway_deployment.release["r1"].id
    error_message = "prod must serve release r1."
  }
}

# Without a canary release the canary uses the stage's own release.
run "canary_defaults_to_the_stage_release" {
  command = apply

  variables {
    releases = ["r1", "r2"]
    stages = {
      dev  = { release = "r1", canary = { percent_traffic = 10 } }
      prod = { release = "r1" }
    }
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].canary_settings[0].deployment_id == aws_api_gateway_deployment.release["r1"].id
    error_message = "Without canary.release the canary must use the stage's release."
  }
}

# With canary.release the canary share goes to another release: a canary of a new API definition.
run "canary_release_sends_the_canary_share_to_another_release" {
  command = apply

  variables {
    releases = ["r1", "r2"]
    stages = {
      dev  = { release = "r1", canary = { percent_traffic = 10, release = "r2" } }
      prod = { release = "r1" }
    }
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].deployment_id == aws_api_gateway_deployment.release["r1"].id
    error_message = "The stage itself must keep serving r1."
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].canary_settings[0].deployment_id == aws_api_gateway_deployment.release["r2"].id
    error_message = "The canary share must go to r2."
  }
}

# A stage that serves no release, or one that is not listed, must be refused before anything is planned.
run "every_stage_needs_a_listed_release" {
  command = plan

  variables {
    releases = ["r1"]
    stages   = { dev = { release = "r1" }, prod = { release = "r9" } }
  }

  expect_failures = [aws_api_gateway_rest_api.this]
}

run "a_release_needs_releases" {
  command = plan

  variables {
    stages = { dev = { release = "r1" }, prod = {} }
  }

  expect_failures = [aws_api_gateway_rest_api.this]
}

run "a_canary_release_must_be_listed" {
  command = plan

  variables {
    releases = ["r1"]
    stages   = { dev = { release = "r1", canary = { percent_traffic = 10, release = "r2" } }, prod = { release = "r1" } }
  }

  expect_failures = [aws_api_gateway_rest_api.this]
}
