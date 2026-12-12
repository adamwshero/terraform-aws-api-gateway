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
  stage_names        = ["dev"]
  rest_api_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "execute-api:/*" }]
  })
}

# Issue #17: an API without a custom domain must not create domain resources or mappings.
run "no_custom_domain" {
  command = plan

  variables {
    create_api_domain_name = false
    domain_names           = null
  }

  assert {
    condition = (
      length(aws_api_gateway_domain_name.regional_acm) + length(aws_api_gateway_domain_name.regional_iam) +
      length(aws_api_gateway_domain_name.edge_acm) + length(aws_api_gateway_domain_name.edge_iam) == 0
    )
    error_message = "No custom domain was requested, so no domain names may be created."
  }

  assert {
    condition = (
      length(aws_api_gateway_base_path_mapping.existing) + length(aws_api_gateway_base_path_mapping.regional_acm) +
      length(aws_api_gateway_base_path_mapping.regional_iam) + length(aws_api_gateway_base_path_mapping.edge_acm) +
      length(aws_api_gateway_base_path_mapping.edge_iam) == 0
    )
    error_message = "No custom domain was requested, so no base path mappings may be created."
  }
}

# Mapping to domains created elsewhere must not create (and later destroy) those domains.
run "existing_custom_domain" {
  command = plan

  variables {
    create_api_domain_name = false
    domain_names           = ["api.example.com"]
  }

  assert {
    condition     = length(aws_api_gateway_base_path_mapping.existing) == 1
    error_message = "An existing domain must get one base path mapping per stage."
  }

  assert {
    condition     = length(aws_api_gateway_domain_name.regional_acm) + length(aws_api_gateway_domain_name.edge_acm) == 0
    error_message = "An existing domain is owned elsewhere and must not be created by this module."
  }
}

# Each stage gets its own regional domain and mapping.
run "new_regional_domain_per_stage" {
  command = plan

  variables {
    stage_names            = ["dev", "prod"]
    endpoint_type          = "REGIONAL"
    create_api_domain_name = true
    certificate_type       = "ACM"
    domain_names           = ["dev.example.com", "prod.example.com"]
    domain_certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/11111111-1111-1111-1111-111111111111"
  }

  assert {
    condition     = length(aws_api_gateway_domain_name.regional_acm) == 2 && length(aws_api_gateway_base_path_mapping.regional_acm) == 2
    error_message = "Two stages with two domains must create two regional domains and two mappings."
  }

  assert {
    condition     = aws_api_gateway_domain_name.regional_acm[1].domain_name == "prod.example.com"
    error_message = "Domains must line up with stages by position."
  }
}

# Usage plans must work without API keys. The keys were skipped but their usage plan keys were not ("Invalid index").
run "usage_plan_without_api_keys" {
  command = plan

  variables {
    create_usage_plan = true
    enable_api_key    = false
    api_keys          = [{ name = "partner", key_type = "API_KEY", usage_plan = "basic" }]
    usage_plans = [{
      name        = "basic", description = "Basic plan.", burst_limit = 5, rate_limit = 10,
      quota_limit = 1000, quota_offset = 0, quota_period = "WEEK", stages = ["dev"]
    }]
  }

  assert {
    condition     = length(aws_api_gateway_usage_plan.this) == 1
    error_message = "The usage plan must still be created when API keys are off."
  }

  assert {
    condition     = length(aws_api_gateway_api_key.this) == 0 && length(aws_api_gateway_usage_plan_key.this) == 0
    error_message = "With enable_api_key = false there are no keys, so nothing may try to attach one."
  }
}

# The module must plan before any stage exists, and the stage outputs must say "none" rather than fail.
run "no_stages_yet" {
  command = plan

  variables {
    stage_names = []
  }

  assert {
    condition     = output.api_gateway_rest_api_stage_invoke_url == null && output.api_gateway_rest_api_stage_arn == null
    error_message = "With no stages the stage outputs must be null."
  }
}

# Provider 5.75.0 made canary_settings.deployment_id required; the canary inputs must still reach the stage.
run "canary_settings_reach_the_stage" {
  command = plan

  variables {
    enable_canary            = true
    percent_traffic          = 10
    stage_variables          = { backend = "main" }
    stage_variable_overrides = { backend = "canary" }
  }

  assert {
    condition     = aws_api_gateway_stage.this[0].canary_settings[0].percent_traffic == 10
    error_message = "percent_traffic must be passed to the stage's canary settings."
  }

  assert {
    condition     = aws_api_gateway_stage.this[0].canary_settings[0].stage_variable_overrides["backend"] == "canary"
    error_message = "Canary traffic must see the overridden stage variables."
  }
}

# With redeploy_on_every_apply = false the redeploy trigger may only depend on inputs, never on the clock,
# so it is known while planning and a plan with no changes can be clean. (Whether the deployment is really
# kept needs the real provider: the mocked one cannot tell a replacement from an update.)
run "redeploy_trigger_is_not_time_based" {
  command = plan

  variables {
    redeploy_on_every_apply = false
  }

  assert {
    condition     = aws_api_gateway_deployment.this[0].triggers["redeployment"] != ""
    error_message = "The redeploy trigger must be known at plan time when redeploy_on_every_apply is false."
  }
}

# The README writes method settings keys as "dev /*/*". API Gateway rejects a leading slash
# ("'/*/*' is not a valid method path"), so the path must reach the provider as "*/*".
run "method_settings_key_with_leading_slash" {
  command = plan

  variables {
    method_settings = { "dev /*/*" = { metrics_enabled = true } }
  }

  assert {
    condition     = aws_api_gateway_method_settings.this["dev /*/*"].method_path == "*/*"
    error_message = "The method path must not start with a slash."
  }
}

# Leaving throttling out must mean "no method-level throttle" (-1). The old default of 0 is never
# sent to AWS, which keeps the account limits, so every plan showed the throttle changing back to 0.
run "throttling_left_out_means_no_method_throttle" {
  command = plan

  variables {
    method_settings = { "dev */*" = { metrics_enabled = true } }
  }

  assert {
    condition = (
      aws_api_gateway_method_settings.this["dev */*"].settings[0].throttling_burst_limit == -1 &&
      aws_api_gateway_method_settings.this["dev */*"].settings[0].throttling_rate_limit == -1
    )
    error_message = "Throttling left out must be -1, the value AWS stores back unchanged."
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
    condition     = strcontains(aws_api_gateway_rest_api_policy.this[0].policy, "\"arn:aws:execute-api:us-east-1:111111111111:abc123/*\"")
    error_message = "execute-api:/* must be sent as the API's full ARN."
  }

  assert {
    condition     = !strcontains(aws_api_gateway_rest_api_policy.this[0].policy, "\"execute-api:/")
    error_message = "No execute-api:/ shorthand may be left in the policy that is sent."
  }
}

# The default domain_base_path is "/", which API Gateway rejects ("doesn't support the slash character (/) in
# base path mappings"). "/" must map the API at the root of the domain instead.
run "default_base_path_maps_the_domain_root" {
  command = plan

  variables {
    create_api_domain_name = true
    endpoint_type          = "REGIONAL"
    certificate_type       = "ACM"
    domain_names           = ["api.example.com"]
    domain_certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/11111111-1111-1111-1111-111111111111"
  }

  assert {
    condition     = aws_api_gateway_base_path_mapping.regional_acm[0].base_path == null
    error_message = "The default base path \"/\" must map the API at the root of the domain."
  }
}

# Slashes around a base path must be removed, since API Gateway rejects any slash in it.
run "base_path_slashes_are_trimmed" {
  command = plan

  variables {
    create_api_domain_name = false
    domain_names           = ["api.example.com"]
    domain_base_path       = "/v1/"
  }

  assert {
    condition     = aws_api_gateway_base_path_mapping.existing[0].base_path == "v1"
    error_message = "\"/v1/\" must be sent as \"v1\"."
  }
}

# Usage plan names are used as given; client_name appends " for <client>." to the description.
run "usage_plan_name_and_client_description" {
  command = plan

  variables {
    create_usage_plan = true
    enable_api_key    = true
    client_name       = "acme"
    api_keys          = [{ name = "partner", key_type = "API_KEY", usage_plan = "basic" }]
    usage_plans = [{
      name        = "basic", description = "Basic plan", burst_limit = 5, rate_limit = 10,
      quota_limit = 1000, quota_offset = 0, quota_period = "WEEK", stages = ["dev"]
    }]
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

run "usage_plan_description_without_client_name" {
  command = plan

  variables {
    create_usage_plan = true
    enable_api_key    = true
    api_keys          = [{ name = "partner", key_type = "API_KEY", usage_plan = "basic" }]
    usage_plans = [{
      name        = "basic", description = "Basic plan", burst_limit = 5, rate_limit = 10,
      quota_limit = 1000, quota_offset = 0, quota_period = "WEEK", stages = ["dev"]
    }]
  }

  assert {
    condition     = aws_api_gateway_usage_plan.this["basic"].description == "Basic plan"
    error_message = "Without client_name the description must be used as given."
  }
}

# Several API keys can share one usage plan: each key names its plan in `usage_plan`.
run "several_api_keys_share_one_usage_plan" {
  command = apply

  variables {
    create_usage_plan = true
    enable_api_key    = true
    api_keys = [
      { name = "partner-a", key_type = "API_KEY", usage_plan = "partners" },
      { name = "partner-b", key_type = "API_KEY", usage_plan = "partners" },
      { name = "partner-c", key_type = "API_KEY", usage_plan = "partners" },
    ]
    usage_plans = [{
      name        = "partners", description = "Shared partner plan", burst_limit = 5, rate_limit = 10,
      quota_limit = 1000, quota_offset = 0, quota_period = "WEEK", stages = ["dev"]
    }]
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
