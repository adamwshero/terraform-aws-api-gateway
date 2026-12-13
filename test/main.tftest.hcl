# Unit tests with a mocked AWS provider: no AWS account or credentials needed.
# Run from the repository root (Terraform >= 1.11, for override_during):
#   terraform init -test-directory=test && terraform test -test-directory=test
# The tests live in test/ rather than the default tests/ because terraform init loads tests/ when the module is
# the root module (as under Terragrunt), and Terraform 1.6 to 1.10 cannot parse these test files.

mock_provider "aws" {
  # The stage validates its access log destination as an ARN, so the mocked log group needs a real-looking one.
  mock_resource "aws_cloudwatch_log_group" {
    defaults = {
      arn = "arn:aws:logs:us-east-1:111111111111:log-group:unit-test"
    }
  }

  mock_resource "aws_api_gateway_rest_api" {
    defaults = {
      execution_arn = "arn:aws:execute-api:us-east-1:111111111111:abc123"
    }
  }

  # WAF associations validate the stage ARN.
  mock_resource "aws_api_gateway_stage" {
    defaults = {
      arn = "arn:aws:apigateway:us-east-1::/restapis/abc123/stages/unit"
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
  stages             = { dev = {} }
  rest_api_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "execute-api:/*" }]
  })
}

# Stages are keyed by name, so removing or reordering one stage never renames or replaces another.
run "stages_are_keyed_by_name" {
  command = plan

  variables {
    stages = { dev = {}, prod = {} }
  }

  assert {
    condition     = aws_api_gateway_stage.this["prod"].stage_name == "prod" && aws_api_gateway_stage.this["dev"].stage_name == "dev"
    error_message = "Each stage must be addressed by its own name."
  }
}

# Stage settings are per stage: dev and prod can have different stage variables in one API.
run "stage_settings_are_per_stage" {
  command = plan

  variables {
    stages = {
      dev  = { variables = { backend = "dev.internal" }, xray_tracing_enabled = true }
      prod = { variables = { backend = "prod.internal" } }
    }
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].variables["backend"] == "dev.internal" && aws_api_gateway_stage.this["prod"].variables["backend"] == "prod.internal"
    error_message = "Each stage must get its own stage variables."
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].xray_tracing_enabled && !aws_api_gateway_stage.this["prod"].xray_tracing_enabled
    error_message = "X-Ray must be on only for the stage that asked for it."
  }
}

# A cache cluster is billed by the hour, so a stage gets one only when it asks for it.
run "cache_cluster_is_off_by_default" {
  command = plan

  assert {
    condition     = aws_api_gateway_stage.this["dev"].cache_cluster_enabled == false
    error_message = "A stage must not get a cache cluster unless it sets cache_cluster_enabled."
  }
}

# All stages serve the API's one deployment (1.x created an identical deployment per stage).
run "stages_share_one_deployment" {
  command = apply

  variables {
    stages = { dev = {}, prod = {} }
  }

  assert {
    condition     = length(aws_api_gateway_deployment.this) == 1
    error_message = "The API must have exactly one deployment for all its stages."
  }

  assert {
    condition = (
      aws_api_gateway_stage.this["dev"].deployment_id == aws_api_gateway_deployment.this[0].id &&
      aws_api_gateway_stage.this["prod"].deployment_id == aws_api_gateway_deployment.this[0].id
    )
    error_message = "Every stage must serve the API's deployment."
  }
}

# The redeploy trigger may only depend on inputs, never on the clock, so a plan with no changes is clean.
# (Whether the deployment is really kept needs the real provider: the mocked one cannot tell a replacement
# from an update.)
run "redeploy_trigger_is_not_time_based_by_default" {
  command = plan

  assert {
    condition     = aws_api_gateway_deployment.this[0].triggers["redeployment"] != ""
    error_message = "The redeploy trigger must be known at plan time unless redeploy_on_every_apply is set."
  }
}

# Removing a stage in 1.x destroyed one of the per-stage policy copies, which deleted the API's only policy.
# There must be exactly one policy, however many stages there are.
run "one_policy_per_api" {
  command = plan

  variables {
    stages = { dev = {}, staging = {}, prod = {} }
  }

  assert {
    condition     = length(aws_api_gateway_rest_api_policy.api) == 1
    error_message = "Three stages must still share one resource policy."
  }
}

run "no_policy_without_rest_api_policy" {
  command = plan

  variables {
    rest_api_policy = null
  }

  assert {
    condition     = length(aws_api_gateway_rest_api_policy.api) == 0
    error_message = "Without rest_api_policy no policy may be created."
  }
}

# The examples' policies use "execute-api:/*". AWS stores that as the API's full ARN, so the module must
# send the full ARN or every plan shows the policy changing back.
run "policy_shorthand_is_sent_as_the_full_arn" {
  command = plan

  override_resource {
    target          = aws_api_gateway_rest_api.this
    override_during = plan
    values = {
      execution_arn = "arn:aws:execute-api:us-east-1:111111111111:abc123"
    }
  }

  assert {
    condition     = strcontains(aws_api_gateway_rest_api_policy.api[0].policy, "\"arn:aws:execute-api:us-east-1:111111111111:abc123/*\"")
    error_message = "execute-api:/* must be sent as the API's full ARN."
  }

  assert {
    condition     = !strcontains(aws_api_gateway_rest_api_policy.api[0].policy, "\"execute-api:/")
    error_message = "No execute-api:/ shorthand may be left in the policy that is sent."
  }
}

# The account setting is one per region and shared by every API there, and with provider 6.x destroying it
# resets the region's logging role. The module must leave it alone unless asked.
run "account_settings_are_not_managed_by_default" {
  command = plan

  variables {
    cloudwatch_role_arn = "arn:aws:iam::111111111111:role/logging"
  }

  assert {
    condition     = length(aws_api_gateway_account.settings) == 0
    error_message = "The region's account setting must not be managed without manage_account_settings."
  }
}

run "account_settings_when_asked" {
  command = plan

  variables {
    manage_account_settings = true
    cloudwatch_role_arn     = "arn:aws:iam::111111111111:role/logging"
  }

  assert {
    condition     = aws_api_gateway_account.settings[0].cloudwatch_role_arn == "arn:aws:iam::111111111111:role/logging"
    error_message = "With manage_account_settings the region's logging role must be set to cloudwatch_role_arn."
  }
}

run "account_settings_need_a_role" {
  command = plan

  variables {
    manage_account_settings = true
  }

  expect_failures = [aws_api_gateway_rest_api.this]
}

# The module must plan before any stage exists: no deployment, empty stage outputs.
run "no_stages_yet" {
  command = plan

  variables {
    stages = {}
  }

  assert {
    condition     = length(aws_api_gateway_deployment.this) == 0 && length(output.stages) == 0
    error_message = "With no stages there is nothing to deploy and the stages output must be empty."
  }
}

# Access logging is optional: no format, no log group and no access log settings.
run "access_logs_are_optional" {
  command = plan

  variables {
    access_log_format = null
  }

  assert {
    condition     = length(aws_cloudwatch_log_group.this) == 0 && length(aws_api_gateway_stage.this["dev"].access_log_settings) == 0
    error_message = "Without access_log_format there must be no log group and no access log settings."
  }
}

# Canary settings reach the stage: the canary share sees the overridden stage variables.
run "canary_settings_reach_the_stage" {
  command = apply

  variables {
    stages = {
      dev = {
        variables = { backend = "main" }
        canary    = { percent_traffic = 10, stage_variable_overrides = { backend = "canary" } }
      }
    }
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].canary_settings[0].percent_traffic == 10
    error_message = "percent_traffic must be passed to the stage's canary settings."
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].canary_settings[0].stage_variable_overrides["backend"] == "canary"
    error_message = "Canary traffic must see the overridden stage variables."
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].canary_settings[0].deployment_id == aws_api_gateway_deployment.this[0].id
    error_message = "Without a canary release the canary must use the stage's own deployment."
  }
}

# The README wrote method paths as "/*/*". API Gateway rejects a leading slash ("'/*/*' is not a valid method
# path"), so the path must reach the provider as "*/*", under the 1.x key "<stage> <path>".
run "method_path_leading_slash_is_removed" {
  command = plan

  variables {
    stages = { dev = { method_settings = { "/*/*" = { metrics_enabled = true } } } }
  }

  assert {
    condition     = aws_api_gateway_method_settings.this["dev */*"].method_path == "*/*"
    error_message = "The method path must not start with a slash."
  }
}

# Leaving throttling out must mean "no method-level throttle" (-1). A missing value is never sent to AWS, which
# then keeps the account limits, so every plan showed the throttle changing back.
run "throttling_left_out_means_no_method_throttle" {
  command = plan

  variables {
    stages = { dev = { method_settings = { "*/*" = { metrics_enabled = true } } } }
  }

  assert {
    condition = (
      aws_api_gateway_method_settings.this["dev */*"].settings[0].throttling_burst_limit == -1 &&
      aws_api_gateway_method_settings.this["dev */*"].settings[0].throttling_rate_limit == -1
    )
    error_message = "Throttling left out must be -1, the value AWS stores back unchanged."
  }
}

# Settings left out must not be sent, so AWS's defaults apply. The mocked provider plays AWS: it fills in
# require_authorization_for_cache_control = true and SUCCEED_WITH_RESPONSE_HEADER only when nothing was sent.
# 1.x sent false, which the provider drops on create, so the first apply never settled.
run "unset_method_settings_keep_aws_defaults" {
  command = apply

  override_resource {
    target = aws_api_gateway_method_settings.this
    values = {
      settings = {
        require_authorization_for_cache_control    = true
        unauthorized_cache_control_header_strategy = "SUCCEED_WITH_RESPONSE_HEADER"
        caching_enabled                            = false
        cache_ttl_in_seconds                       = 300
      }
    }
  }

  variables {
    stages = { dev = { method_settings = { "*/*" = { metrics_enabled = true, logging_level = "INFO" } } } }
  }

  assert {
    condition     = aws_api_gateway_method_settings.this["dev */*"].settings[0].require_authorization_for_cache_control == true
    error_message = "require_authorization_for_cache_control must be left to AWS (true), not sent as false."
  }

  assert {
    condition     = aws_api_gateway_method_settings.this["dev */*"].settings[0].unauthorized_cache_control_header_strategy == "SUCCEED_WITH_RESPONSE_HEADER"
    error_message = "unauthorized_cache_control_header_strategy must be left to AWS, not sent as FAIL_WITH_403."
  }
}

# Usage plans must work without API keys, and keys without a usage plan.
run "usage_plan_and_keys_are_independent" {
  command = plan

  variables {
    usage_plans = [{ name = "basic", stages = ["dev"], quota_limit = 1000, quota_period = "WEEK" }]
    api_keys    = [{ name = "internal" }]
  }

  assert {
    condition     = length(aws_api_gateway_usage_plan.this) == 1 && length(aws_api_gateway_api_key.this) == 1
    error_message = "The usage plan and the key must both be created."
  }

  assert {
    condition     = length(aws_api_gateway_usage_plan_key.this) == 0
    error_message = "A key without usage_plan must not be attached to any plan."
  }

  assert {
    condition     = length(aws_api_gateway_usage_plan.this["basic"].throttle_settings) == 0
    error_message = "A plan without burst_limit or rate_limit must not send throttle settings."
  }
}

# Usage plan names are used as given; client_name appends " for <client>." to the description.
run "usage_plan_name_and_client_description" {
  command = plan

  variables {
    client_name = "acme"
    usage_plans = [{ name = "basic", description = "Basic plan", stages = ["dev"] }]
  }

  assert {
    condition     = aws_api_gateway_usage_plan.this["basic"].name == "basic"
    error_message = "The usage plan name must be used as given."
  }

  assert {
    condition     = aws_api_gateway_usage_plan.this["basic"].description == "Basic plan for acme."
    error_message = "client_name must be appended to the usage plan description."
  }
}

# Per-method throttles belong to the stage named in their key and keep the method path.
run "usage_plan_method_throttles" {
  command = plan

  variables {
    stages = { dev = {}, prod = {} }
    usage_plans = [{
      name             = "partners"
      stages           = ["dev", "prod"]
      method_throttles = { "prod /orders/GET" = { burst_limit = 5, rate_limit = 2 } }
    }]
  }

  assert {
    condition = alltrue([
      for s in aws_api_gateway_usage_plan.this["partners"].api_stages :
      s.stage == "prod" ? length(s.throttle) == 1 && one(s.throttle).path == "/orders/GET" && one(s.throttle).rate_limit == 2 : length(s.throttle) == 0
    ])
    error_message = "The throttle must apply to prod's /orders/GET only."
  }
}

# Several API keys can share one usage plan: each key names its plan in `usage_plan`.
run "several_api_keys_share_one_usage_plan" {
  command = apply

  variables {
    api_keys = [
      { name = "partner-a", usage_plan = "partners" },
      { name = "partner-b", usage_plan = "partners" },
      { name = "partner-c", usage_plan = "partners" },
    ]
    usage_plans = [{ name = "partners", description = "Shared partner plan", stages = ["dev"] }]
  }

  assert {
    condition     = length(aws_api_gateway_usage_plan.this) == 1 && length(aws_api_gateway_api_key.this) == 3
    error_message = "Three keys and one usage plan must be created."
  }

  assert {
    condition = alltrue([
      for k in aws_api_gateway_usage_plan_key.this : k.usage_plan_id == aws_api_gateway_usage_plan.this["partners"].id
    ]) && length(aws_api_gateway_usage_plan_key.this) == 3
    error_message = "Each of the three keys must be attached to the shared usage plan."
  }
}

# WAF is per stage: only the stage that names a web ACL gets an association.
run "waf_is_per_stage" {
  command = plan

  variables {
    stages = {
      dev  = {}
      prod = { waf = { web_acl_arn = "arn:aws:wafv2:us-east-1:111111111111:regional/webacl/prod/11111111-1111-1111-1111-111111111111" } }
    }
  }

  assert {
    condition     = keys(aws_wafv2_web_acl_association.this) == ["prod"]
    error_message = "Only prod named a web ACL, so only prod may be associated."
  }
}

# Stage tags are merged on top of the module's tags.
run "stage_tags_merge_with_module_tags" {
  command = plan

  variables {
    tags   = { team = "api", env = "shared" }
    stages = { dev = { tags = { env = "dev" } } }
  }

  assert {
    condition     = aws_api_gateway_stage.this["dev"].tags["team"] == "api" && aws_api_gateway_stage.this["dev"].tags["env"] == "dev"
    error_message = "A stage must get the module's tags, with its own tags winning."
  }
}
