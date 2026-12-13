# Unit tests for custom domains, routing rules, execution log delivery, AgentCore MCP targets and the REST API
# settings added in 2.0.0, with a mocked AWS provider.

mock_provider "aws" {
  mock_resource "aws_api_gateway_rest_api" {
    defaults = {
      execution_arn = "arn:aws:execute-api:us-east-1:111111111111:abc123"
    }
  }

  mock_resource "aws_api_gateway_stage" {
    defaults = {
      arn = "arn:aws:apigateway:us-east-1::/restapis/abc123/stages/unit"
    }
  }

  mock_resource "aws_api_gateway_domain_name" {
    defaults = {
      arn            = "arn:aws:apigateway:us-east-1::/domainnames/unit"
      domain_name_id = "unit1234"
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
  endpoint_type      = "REGIONAL"
  stages             = { dev = {} }
}

# Issue #17: an API without a custom domain must not create domain resources or mappings.
run "no_custom_domain" {
  command = plan

  assert {
    condition     = length(aws_api_gateway_domain_name.this) + length(aws_api_gateway_base_path_mapping.this) + length(aws_apigatewayv2_api_mapping.this) == 0
    error_message = "No custom domain was requested, so no domain names or mappings may be created."
  }
}

# Mapping to a domain created elsewhere must not create (and later destroy) that domain.
run "existing_custom_domain" {
  command = plan

  variables {
    stages = { dev = { domain_mappings = [{ domain_name = "api.example.com", base_path = "v1" }] } }
  }

  assert {
    condition     = length(aws_api_gateway_domain_name.this) == 0
    error_message = "A domain that is not in domain_names is owned elsewhere and must not be created."
  }

  assert {
    condition     = aws_api_gateway_base_path_mapping.this["api.example.com/v1"].domain_name == "api.example.com"
    error_message = "The stage must be mapped to the existing domain."
  }
}

# One domain can serve several stages at different base paths (1.x allowed one domain per stage).
run "stages_share_a_domain_at_different_base_paths" {
  command = plan

  variables {
    domain_names = { "api.example.com" = { certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/1" } }
    stages = {
      dev  = { domain_mappings = [{ domain_name = "api.example.com", base_path = "dev" }] }
      prod = { domain_mappings = [{ domain_name = "api.example.com" }] }
    }
  }

  assert {
    condition     = length(aws_api_gateway_domain_name.this) == 1 && length(aws_api_gateway_base_path_mapping.this) == 2
    error_message = "Two stages on one domain must create one domain and two mappings."
  }

  assert {
    condition     = aws_api_gateway_base_path_mapping.this["api.example.com/"].stage_name == "prod" && aws_api_gateway_base_path_mapping.this["api.example.com/dev"].stage_name == "dev"
    error_message = "Each base path must map to its own stage."
  }
}

# API Gateway rejects "/" as a base path, so null, "" and "/" all mean the root of the domain, and slashes
# around a base path are removed.
run "base_path_root_and_slashes" {
  command = plan

  variables {
    stages = {
      dev  = { domain_mappings = [{ domain_name = "a.example.com", base_path = "/" }] }
      prod = { domain_mappings = [{ domain_name = "b.example.com", base_path = "/v1/" }] }
    }
  }

  assert {
    condition     = aws_api_gateway_base_path_mapping.this["a.example.com/"].base_path == null
    error_message = "\"/\" must map the API at the root of the domain."
  }

  assert {
    condition     = aws_api_gateway_base_path_mapping.this["b.example.com/v1"].base_path == "v1"
    error_message = "\"/v1/\" must be sent as \"v1\"."
  }
}

# Base paths with a slash inside are multi-level mappings, which only the V2 API mapping resource creates.
run "multi_level_base_path_uses_an_api_mapping" {
  command = plan

  variables {
    stages = { dev = { domain_mappings = [{ domain_name = "api.example.com", base_path = "/v1/orders" }] } }
  }

  assert {
    condition     = length(aws_api_gateway_base_path_mapping.this) == 0 && aws_apigatewayv2_api_mapping.this["api.example.com/v1/orders"].api_mapping_key == "v1/orders"
    error_message = "\"v1/orders\" must be created as a V2 API mapping, not a base path mapping."
  }
}

# The ACM certificate goes to the argument AWS expects for each endpoint type.
run "certificate_argument_follows_the_endpoint_type" {
  command = plan

  variables {
    domain_names = {
      "regional.example.com" = { certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/r" }
      "edge.example.com"     = { endpoint_type = "EDGE", certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/e" }
    }
  }

  assert {
    condition = (
      aws_api_gateway_domain_name.this["regional.example.com"].regional_certificate_arn == "arn:aws:acm:us-east-1:111111111111:certificate/r" &&
      aws_api_gateway_domain_name.this["regional.example.com"].certificate_arn == null
    )
    error_message = "A REGIONAL domain must get its certificate as regional_certificate_arn."
  }

  assert {
    condition = (
      aws_api_gateway_domain_name.this["edge.example.com"].certificate_arn == "arn:aws:acm:us-east-1:111111111111:certificate/e" &&
      aws_api_gateway_domain_name.this["edge.example.com"].regional_certificate_arn == null
    )
    error_message = "An EDGE domain must get its certificate as certificate_arn."
  }
}

# A PRIVATE domain: its VPC endpoints are associated, and mappings name it by domain_name_id.
run "private_domain_access_and_mapping" {
  command = apply

  variables {
    endpoint_type   = "PRIVATE"
    rest_api_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    domain_names = {
      "private.example.com" = {
        certificate_arn  = "arn:aws:acm:us-east-1:111111111111:certificate/p"
        policy           = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
        vpc_endpoint_ids = ["vpce-1", "vpce-2"]
      }
    }
    stages = { dev = { domain_mappings = [{ domain_name = "private.example.com" }] } }
  }

  assert {
    condition     = aws_api_gateway_domain_name.this["private.example.com"].endpoint_configuration[0].types == tolist(["PRIVATE"])
    error_message = "The domain must take the API's PRIVATE endpoint type."
  }

  assert {
    condition = (
      length(aws_api_gateway_domain_name_access_association.this) == 2 &&
      alltrue([for a in aws_api_gateway_domain_name_access_association.this : a.domain_name_arn == aws_api_gateway_domain_name.this["private.example.com"].arn])
    )
    error_message = "Each VPC endpoint must be associated with the private domain."
  }

  assert {
    condition     = aws_api_gateway_base_path_mapping.this["private.example.com/"].domain_name_id == aws_api_gateway_domain_name.this["private.example.com"].domain_name_id
    error_message = "A mapping to a private domain must name it by domain_name_id."
  }
}

# Routing rules send matching requests to the right stage of this API.
run "routing_rules" {
  command = plan

  variables {
    domain_names = { "api.example.com" = { certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/1", routing_mode = "ROUTING_RULE_ONLY" } }
    stages       = { dev = {}, prod = {} }
    routing_rules = {
      beta = { domain_name = "api.example.com", priority = 10, stage = "dev", headers = [{ header = "x-version", value_glob = "beta" }] }
      v1   = { domain_name = "api.example.com", priority = 20, stage = "prod", base_paths = ["v1"], strip_base_path = true }
    }
  }

  assert {
    condition     = aws_apigatewayv2_routing_rule.this["beta"].action[0].invoke_api[0].stage == "dev" && aws_apigatewayv2_routing_rule.this["v1"].action[0].invoke_api[0].stage == "prod"
    error_message = "Each rule must send requests to its own stage."
  }

  assert {
    condition = (
      length(aws_apigatewayv2_routing_rule.this["beta"].condition) == 1 &&
      aws_apigatewayv2_routing_rule.this["beta"].condition[0].match_headers[0].any_of[0].header == "x-version" &&
      aws_apigatewayv2_routing_rule.this["v1"].condition[0].match_base_paths[0].any_of == toset(["v1"])
    )
    error_message = "Header and base path conditions must reach the rules."
  }

  # AWS stores strip_base_path as false when it is not set, so sending null drifts on every plan.
  assert {
    condition     = aws_apigatewayv2_routing_rule.this["beta"].action[0].invoke_api[0].strip_base_path == false
    error_message = "strip_base_path left out must be sent as false."
  }
}

run "routing_rule_needs_a_stage_of_this_api" {
  command = plan

  variables {
    routing_rules = { beta = { domain_name = "api.example.com", priority = 10, stage = "nope" } }
  }

  expect_failures = [aws_api_gateway_rest_api.this]
}

# Execution logs to your own destinations: one delivery source per stage, named by the stage ARN with the
# account (the stage's own ARN has none), and one delivery per destination.
run "execution_log_delivery" {
  command = plan

  variables {
    stages = {
      dev = {
        method_settings                = { "*/*" = { logging_level = "INFO" } }
        execution_log_destination_arns = ["arn:aws:logs:us-east-1:111111111111:delivery-destination:a", "arn:aws:logs:us-east-1:111111111111:delivery-destination:b"]
      }
      prod = {}
    }
  }

  assert {
    condition     = keys(aws_cloudwatch_log_delivery_source.execution_logs) == ["dev"]
    error_message = "Only dev asked for execution log delivery."
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_source.execution_logs["dev"].log_type == "EXECUTION_LOGS"
    error_message = "The delivery source must carry execution logs."
  }

  assert {
    condition     = length(aws_cloudwatch_log_delivery.execution_logs) == 2
    error_message = "Each destination must get its own delivery."
  }
}

run "execution_log_source_arn_has_the_account" {
  command = apply

  variables {
    stages = { dev = { execution_log_destination_arns = ["arn:aws:logs:us-east-1:111111111111:delivery-destination:a"] } }
  }

  assert {
    condition     = aws_cloudwatch_log_delivery_source.execution_logs["dev"].resource_arn == "arn:aws:apigateway:us-east-1:111111111111:/restapis/${aws_api_gateway_rest_api.this.id}/stages/dev"
    error_message = "The delivery source must name the stage as arn:aws:apigateway:<region>:<account>:/restapis/<id>/stages/<stage>."
  }
}

# AgentCore: a stage with an mcp_target becomes a target of the given gateway, with only the selected tools.
run "mcp_target_with_iam" {
  command = plan

  variables {
    stages = {
      dev = {
        mcp_target = {
          gateway_identifier = "gw-1"
          tool_filters       = [{ path = "/orders", methods = ["GET"] }]
          tool_overrides     = [{ name = "list_orders", path = "/orders", method = "GET" }]
        }
      }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["dev"].target_configuration[0].mcp[0].api_gateway[0].stage == "dev"
    error_message = "The target must point at the stage."
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["dev"].name == "unit-test-api-dev"
    error_message = "The target name must default to <api_name>-<stage>."
  }

  assert {
    condition = (
      length(aws_bedrockagentcore_gateway_target.this["dev"].credential_provider_configuration[0].gateway_iam_role) == 1 &&
      length(aws_bedrockagentcore_gateway_target.this["dev"].credential_provider_configuration[0].api_key) == 0
    )
    error_message = "IAM (the default) must sign with the gateway's role."
  }

  assert {
    condition     = one(aws_bedrockagentcore_gateway_target.this["dev"].target_configuration[0].mcp[0].api_gateway[0].api_gateway_tool_configuration[0].tool_filter).filter_path == "/orders"
    error_message = "Only the operations in tool_filters may become tools."
  }
}

run "mcp_target_with_api_key" {
  command = plan

  variables {
    stages = {
      dev = {
        mcp_target = {
          gateway_identifier = "gw-1"
          tool_filters       = [{ path = "/orders", methods = ["GET"] }]
          outbound_auth      = "API_KEY"
          api_key            = { provider_arn = "arn:aws:bedrock-agentcore:us-east-1:111111111111:token-vault/default/apikeycredentialprovider/k" }
        }
      }
    }
  }

  assert {
    condition = (
      aws_bedrockagentcore_gateway_target.this["dev"].credential_provider_configuration[0].api_key[0].credential_parameter_name == "x-api-key" &&
      aws_bedrockagentcore_gateway_target.this["dev"].credential_provider_configuration[0].api_key[0].credential_location == "HEADER" &&
      length(aws_bedrockagentcore_gateway_target.this["dev"].credential_provider_configuration[0].gateway_iam_role) == 0
    )
    error_message = "API_KEY must send the key in the x-api-key header that API Gateway reads."
  }
}

run "mcp_target_without_auth" {
  command = plan

  variables {
    stages = { dev = { mcp_target = { gateway_identifier = "gw-1", tool_filters = [{ path = "/orders", methods = ["GET"] }], outbound_auth = "NONE" } } }
  }

  assert {
    condition     = length(aws_bedrockagentcore_gateway_target.this["dev"].credential_provider_configuration) == 0
    error_message = "NONE must not configure any outbound credentials."
  }
}

run "mcp_target_refuses_a_private_api" {
  command = plan

  variables {
    endpoint_type   = "PRIVATE"
    rest_api_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    stages          = { dev = { mcp_target = { gateway_identifier = "gw-1", tool_filters = [{ path = "/orders", methods = ["GET"] }] } } }
  }

  expect_failures = [aws_api_gateway_rest_api.this]
}

run "mcp_target_needs_the_default_endpoint" {
  command = plan

  variables {
    disable_execute_api_endpoint = true
    stages                       = { dev = { mcp_target = { gateway_identifier = "gw-1", tool_filters = [{ path = "/orders", methods = ["GET"] }] } } }
  }

  expect_failures = [aws_api_gateway_rest_api.this]
}

run "mcp_target_api_key_needs_a_provider" {
  command = plan

  variables {
    stages = { dev = { mcp_target = { gateway_identifier = "gw-1", tool_filters = [{ path = "/orders", methods = ["GET"] }], outbound_auth = "API_KEY" } } }
  }

  expect_failures = [var.stages]
}

# REST API settings added in 2.0.0 reach the API.
run "rest_api_settings" {
  command = plan

  variables {
    ip_address_type          = "dualstack"
    security_policy          = "SecurityPolicy_TLS13_1_3_2025_09"
    endpoint_access_mode     = "STRICT"
    binary_media_types       = ["image/png"]
    minimum_compression_size = 1024
    api_key_source           = "HEADER"
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.endpoint_configuration[0].ip_address_type == "dualstack"
    error_message = "ip_address_type must reach the endpoint configuration."
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.security_policy == "SecurityPolicy_TLS13_1_3_2025_09" && aws_api_gateway_rest_api.this.endpoint_access_mode == "STRICT"
    error_message = "The security policy and endpoint access mode must reach the API."
  }

  assert {
    condition     = aws_api_gateway_rest_api.this.minimum_compression_size == "1024" && aws_api_gateway_rest_api.this.binary_media_types == tolist(["image/png"])
    error_message = "Compression and binary media types must reach the API."
  }
}

# These settings change the deployed API, so they must be part of the redeploy trigger: the trigger must be
# exactly the hash of the inputs, binary_media_types included.
run "api_settings_are_in_the_redeploy_trigger" {
  command = plan

  variables {
    binary_media_types = ["image/png"]
  }

  assert {
    condition = aws_api_gateway_deployment.this[0].triggers["redeployment"] == sha1(jsonencode([
      var.openapi_definition, var.put_rest_api_mode, var.rest_api_policy, var.models, ["image/png"], null, null, {},
    ]))
    error_message = "binary_media_types must be part of the redeploy trigger."
  }
}

# Provider 6.x can manage resources in another region without a second provider block.
run "region_reaches_every_resource" {
  command = plan

  variables {
    region            = "eu-west-1"
    access_log_format = "{}"
    stages            = { dev = { method_settings = { "*/*" = { metrics_enabled = true } } } }
  }

  assert {
    condition = (
      aws_api_gateway_rest_api.this.region == "eu-west-1" && aws_api_gateway_stage.this["dev"].region == "eu-west-1" &&
      aws_api_gateway_deployment.this[0].region == "eu-west-1" && aws_api_gateway_method_settings.this["dev */*"].region == "eu-west-1" &&
      aws_cloudwatch_log_group.this[0].region == "eu-west-1"
    )
    error_message = "region must be passed to every resource."
  }
}

# A web ACL, VPC endpoint or log destination created in the same apply is unknown while planning. The module
# must still plan (1.x and early 2.0 drafts failed with "Invalid for_each argument").
run "inputs_created_in_the_same_apply" {
  command = plan

  module {
    source = "./test/fixtures/same_apply"
  }

  providers = {
    aws = aws
  }

  assert {
    condition     = output.stage_names == ["dev"]
    error_message = "The plan must succeed with inputs that are unknown until apply."
  }
}

# AWS stores "execute-api:/*" in a private domain's policy as the domain's ARN, which ends in an id that only
# exists after the domain is created. The module sends an ARN that matches any id, which AWS keeps as it is.
run "private_domain_policy_shorthand" {
  command = apply

  variables {
    endpoint_type   = "PRIVATE"
    rest_api_policy = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    domain_names = {
      "private.example.com" = {
        certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/p"
        policy          = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "execute-api:/*" }] })
      }
    }
  }

  assert {
    condition     = jsondecode(aws_api_gateway_domain_name.this["private.example.com"].policy).Statement[0].Resource == "arn:aws:execute-api:us-east-1:111111111111:/domainnames/private.example.com+*"
    error_message = "execute-api:/* in a domain policy must be sent as the domain's ARN with a wildcard id."
  }
}

# AgentCore reads the stage only when the target is created or updated. The target must change whenever the stage
# serves a new deployment, or agents keep the tools of the old API (checked in AWS: a redeploy alone left them stale).
run "mcp_target_follows_the_deployment" {
  command = apply

  variables {
    stages = {
      dev = { mcp_target = { gateway_identifier = "gw-1", description = "Orders API", tool_filters = [{ path = "/orders", methods = ["GET"] }] } }
    }
  }

  assert {
    condition     = aws_bedrockagentcore_gateway_target.this["dev"].description == "Orders API (deployment ${aws_api_gateway_stage.this["dev"].deployment_id})"
    error_message = "The target description must carry the stage's deployment id, so a redeploy updates the target."
  }
}
