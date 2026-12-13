resource "aws_api_gateway_rest_api" "this" {
  region                       = var.region
  name                         = var.api_name
  description                  = var.description
  put_rest_api_mode            = var.put_rest_api_mode
  body                         = var.openapi_definition
  api_key_source               = var.api_key_source
  binary_media_types           = var.binary_media_types
  minimum_compression_size     = var.minimum_compression_size == null ? null : tostring(var.minimum_compression_size)
  disable_execute_api_endpoint = var.disable_execute_api_endpoint
  fail_on_warnings             = var.fail_on_warnings
  parameters                   = var.parameters
  security_policy              = var.security_policy
  endpoint_access_mode         = var.endpoint_access_mode
  tags                         = var.tags

  endpoint_configuration {
    types            = [var.endpoint_type]
    vpc_endpoint_ids = var.vpc_endpoint_ids
    ip_address_type  = var.ip_address_type
  }

  # Checks that compare inputs with each other (a variable's own validation can only read that variable before
  # Terraform 1.9). They are here so they fail before anything else is planned.
  lifecycle {
    precondition {
      condition     = local.release_mode || alltrue([for s in values(var.stages) : s.release == null && try(s.canary.release, null) == null])
      error_message = "A stage names a release, but releases is empty. Add the release names to releases."
    }

    precondition {
      condition     = !local.release_mode || alltrue([for s in values(var.stages) : s.release != null && contains(var.releases, coalesce(s.release, "-"))])
      error_message = "With releases set, every stage needs a release that is listed in releases."
    }

    precondition {
      condition     = alltrue([for s in values(var.stages) : try(s.canary.release, null) == null || contains(var.releases, try(s.canary.release, "-"))])
      error_message = "A canary release must be listed in releases."
    }

    precondition {
      condition     = !local.mcp_enabled || var.endpoint_type != "PRIVATE"
      error_message = "AgentCore gateways cannot reach a PRIVATE API. Use REGIONAL or EDGE for an API with an mcp_target."
    }

    precondition {
      condition     = !local.mcp_enabled || var.disable_execute_api_endpoint != true
      error_message = "AgentCore gateways call the default execute-api endpoint, so disable_execute_api_endpoint must stay off with an mcp_target."
    }

    precondition {
      condition     = alltrue([for r in values(var.routing_rules) : contains(keys(var.stages), r.stage)])
      error_message = "Every routing rule must send requests to a stage in stages."
    }

    precondition {
      condition     = !var.manage_account_settings || var.cloudwatch_role_arn != null
      error_message = "manage_account_settings needs cloudwatch_role_arn."
    }
  }
}

locals {
  # With var.releases set, every stage serves the release it names. Otherwise every stage serves the API's
  # one deployment. (try: the preconditions above explain a missing or unknown release.)
  release_mode = length(var.releases) > 0
  stage_deployment = {
    for name, stage in var.stages : name => (
      local.release_mode ? try(aws_api_gateway_deployment.release[stage.release], null) : try(aws_api_gateway_deployment.this[0], null)
    )
  }

  mcp_enabled = anytrue([for s in values(var.stages) : s.mcp_target != null])
}

resource "aws_api_gateway_deployment" "this" {
  count = !local.release_mode && length(var.stages) > 0 ? 1 : 0

  region      = var.region
  rest_api_id = aws_api_gateway_rest_api.this.id
  description = "Managed by Terraform"
  triggers = {
    # By default the API is redeployed only when an input that changes the deployed API changes, so a plan
    # with no changes is clean. With redeploy_on_every_apply = true it is redeployed on every apply.
    # https://github.com/hashicorp/terraform-provider-aws/issues/162
    redeployment = var.redeploy_on_every_apply ? timestamp() : sha1(jsonencode([
      var.openapi_definition,
      var.put_rest_api_mode,
      var.rest_api_policy,
      var.models,
      var.binary_media_types,
      var.minimum_compression_size,
      var.api_key_source,
      var.redeployment_triggers,
    ]))
  }
  lifecycle {
    create_before_destroy = true
  }

  # A PRIVATE REST API cannot be deployed before its resource policy exists
  # ("Private REST API doesn't have a resource policy attached to it", #16).
  # Models are in the redeploy trigger, so deploy after they are updated too.
  depends_on = [
    aws_api_gateway_rest_api_policy.api,
    aws_api_gateway_model.this,
  ]
}

# Named releases (opt-in): one deployment per name in var.releases. A release is a snapshot of the API taken
# when it is created. It has no triggers and nothing that changes over time, so it is never replaced, and it
# is kept until its name is removed. Stages can roll back to it or be promoted to it.
resource "aws_api_gateway_deployment" "release" {
  for_each = toset(var.releases)

  region      = var.region
  rest_api_id = aws_api_gateway_rest_api.this.id
  description = "Release ${each.key} (managed by Terraform)"

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [
    aws_api_gateway_rest_api_policy.api,
    aws_api_gateway_model.this,
  ]
}

resource "aws_api_gateway_stage" "this" {
  for_each = var.stages

  region                = var.region
  rest_api_id           = aws_api_gateway_rest_api.this.id
  stage_name            = each.key
  description           = "${coalesce(each.value.description, "Managed by Terraform")} - Deployed on ${try(local.stage_deployment[each.key].created_date, "")}"
  deployment_id         = try(local.stage_deployment[each.key].id, null)
  documentation_version = each.value.documentation_version
  cache_cluster_enabled = each.value.cache_cluster_enabled
  cache_cluster_size    = each.value.cache_cluster_size
  client_certificate_id = each.value.client_certificate_id
  variables             = each.value.variables
  xray_tracing_enabled  = each.value.xray_tracing_enabled
  tags                  = merge(var.tags, each.value.tags)

  dynamic "access_log_settings" {
    for_each = var.access_log_format == null ? [] : [var.access_log_format]

    content {
      destination_arn = aws_cloudwatch_log_group.this[0].arn
      format          = access_log_settings.value
    }
  }

  dynamic "canary_settings" {
    for_each = each.value.canary == null ? [] : [each.value.canary]

    content {
      # The stage's own deployment, or another release, which canaries a new API definition.
      deployment_id            = canary_settings.value.release == null ? try(local.stage_deployment[each.key].id, null) : try(aws_api_gateway_deployment.release[canary_settings.value.release].id, null)
      percent_traffic          = canary_settings.value.percent_traffic
      stage_variable_overrides = canary_settings.value.stage_variable_overrides
      use_stage_cache          = canary_settings.value.use_stage_cache
    }
  }

  # Access logs need the region's logging role. With manage_account_settings, set it before the stage, or a
  # first apply can fail with "CloudWatch Logs role ARN must be set in account settings to enable logging".
  depends_on = [aws_api_gateway_account.settings]
}

locals {
  # Keyed "<stage> <method path>" (the 1.x key format). API Gateway rejects a leading slash in a method path.
  method_settings = merge([
    for stage, s in var.stages : {
      for path, settings in s.method_settings : "${stage} ${trimprefix(path, "/")}" => merge(settings, {
        stage = stage
        path  = trimprefix(path, "/")
      })
    }
  ]...)
}

resource "aws_api_gateway_method_settings" "this" {
  for_each = local.method_settings

  region      = var.region
  rest_api_id = aws_api_gateway_rest_api.this.id
  stage_name  = aws_api_gateway_stage.this[each.value.stage].stage_name
  method_path = each.value.path

  # Settings left out are null and not sent, so AWS's defaults apply (for example caching off with a TTL of
  # 300 seconds, and authorization required to invalidate the cache).
  settings {
    metrics_enabled                            = each.value.metrics_enabled
    logging_level                              = each.value.logging_level
    data_trace_enabled                         = each.value.data_trace_enabled
    throttling_burst_limit                     = each.value.throttling_burst_limit
    throttling_rate_limit                      = each.value.throttling_rate_limit
    caching_enabled                            = each.value.caching_enabled
    cache_ttl_in_seconds                       = each.value.cache_ttl_in_seconds
    cache_data_encrypted                       = each.value.cache_data_encrypted
    require_authorization_for_cache_control    = each.value.require_authorization_for_cache_control
    unauthorized_cache_control_header_strategy = each.value.unauthorized_cache_control_header_strategy
  }

  # Execution logs need the region's logging role too (see the stage); execution log delivery waits for these.
  depends_on = [aws_api_gateway_account.settings]
}

# The region's account setting (CloudWatch logging role). Opt-in since 2.0.0; see moved.tf.
resource "aws_api_gateway_account" "settings" {
  count = var.manage_account_settings ? 1 : 0

  region              = var.region
  cloudwatch_role_arn = var.cloudwatch_role_arn
}

resource "aws_api_gateway_api_key" "this" {
  for_each = { for key in var.api_keys : key.name => key }

  region      = var.region
  name        = each.value.name
  description = each.value.description
  enabled     = each.value.enabled
  value       = each.value.value
  customer_id = each.value.customer_id
  tags        = merge(var.tags, each.value.tags)
}

resource "aws_api_gateway_usage_plan" "this" {
  for_each = { for plan in var.usage_plans : plan.name => plan }

  region       = var.region
  name         = each.value.name
  description  = var.client_name == null || each.value.description == null ? each.value.description : "${each.value.description} for ${var.client_name}."
  product_code = each.value.product_code
  tags         = merge(var.tags, each.value.tags)

  dynamic "api_stages" {
    for_each = toset(each.value.stages)

    content {
      api_id = aws_api_gateway_rest_api.this.id
      stage  = try(aws_api_gateway_stage.this[api_stages.value].stage_name, api_stages.value)

      dynamic "throttle" {
        for_each = { for key, limit in each.value.method_throttles : key => limit if split(" ", key)[0] == api_stages.value }

        content {
          path        = trimspace(trimprefix(throttle.key, api_stages.value))
          burst_limit = throttle.value.burst_limit
          rate_limit  = throttle.value.rate_limit
        }
      }
    }
  }

  dynamic "quota_settings" {
    for_each = each.value.quota_limit == null ? [] : [true]

    content {
      limit  = each.value.quota_limit
      offset = each.value.quota_offset
      period = each.value.quota_period
    }
  }

  dynamic "throttle_settings" {
    for_each = each.value.burst_limit == null && each.value.rate_limit == null ? [] : [true]

    content {
      burst_limit = each.value.burst_limit
      rate_limit  = each.value.rate_limit
    }
  }
}

resource "aws_api_gateway_usage_plan_key" "this" {
  for_each = { for key in var.api_keys : key.name => key if key.usage_plan != null }

  region        = var.region
  key_id        = aws_api_gateway_api_key.this[each.key].id
  key_type      = each.value.key_type
  usage_plan_id = aws_api_gateway_usage_plan.this[each.value.usage_plan].id
}

resource "aws_cloudwatch_log_group" "this" {
  count = var.access_log_format == null ? 0 : 1

  region            = var.region
  name              = var.log_group_name
  retention_in_days = var.log_group_retention_in_days
  kms_key_id        = var.log_group_kms_key
  tags              = var.tags
}

resource "aws_wafv2_web_acl_association" "this" {
  # Filtered on the object, not the ARN, so a web ACL created in the same apply still plans.
  for_each = { for name, stage in var.stages : name => stage.waf.web_acl_arn if stage.waf != null }

  region       = var.region
  resource_arn = aws_api_gateway_stage.this[each.key].arn
  web_acl_arn  = each.value
}

##########################################
# Execution logs to your own destinations
##########################################
locals {
  # The delivery source names the stage by an ARN that includes the account, unlike the stage's own ARN.
  # execution_arn is "arn:<partition>:execute-api:<region>:<account>:<api id>".
  execution_arn_parts = split(":", aws_api_gateway_rest_api.this.execution_arn)

  execution_log_stages = { for name, stage in var.stages : name => stage if length(stage.execution_log_destination_arns) > 0 }
  execution_log_deliveries = merge([
    for name, stage in local.execution_log_stages : {
      # Keyed by position: destination ARNs are often unknown until apply.
      for i, arn in stage.execution_log_destination_arns : "${name} ${i}" => { stage = name, destination_arn = arn }
    }
  ]...)
}

resource "aws_cloudwatch_log_delivery_source" "execution_logs" {
  for_each = local.execution_log_stages

  region   = var.region
  name     = substr(replace("${var.api_name}-${each.key}", "/[^a-zA-Z0-9_-]/", "-"), 0, 60)
  log_type = "EXECUTION_LOGS"
  resource_arn = format(
    "arn:%s:apigateway:%s:%s:/restapis/%s/stages/%s",
    local.execution_arn_parts[1], local.execution_arn_parts[3], local.execution_arn_parts[4],
    aws_api_gateway_rest_api.this.id, aws_api_gateway_stage.this[each.key].stage_name
  )
  tags = var.tags

  # AWS refuses a delivery source for a stage without execution logging, which method settings turn on.
  depends_on = [aws_api_gateway_method_settings.this]
}

resource "aws_cloudwatch_log_delivery" "execution_logs" {
  for_each = local.execution_log_deliveries

  region                   = var.region
  delivery_source_name     = aws_cloudwatch_log_delivery_source.execution_logs[each.value.stage].name
  delivery_destination_arn = each.value.destination_arn
  tags                     = var.tags
}

###################################
# Amazon Bedrock AgentCore (MCP)
###################################
# Each stage with an mcp_target becomes a target of an existing AgentCore gateway: AgentCore reads the stage's
# OpenAPI export and offers the operations selected by tool_filters as MCP tools.
resource "aws_bedrockagentcore_gateway_target" "this" {
  for_each = { for name, stage in var.stages : name => stage.mcp_target if stage.mcp_target != null }

  region             = var.region
  gateway_identifier = each.value.gateway_identifier
  name               = coalesce(each.value.name, substr(replace("${var.api_name}-${each.key}", "/[^0-9a-zA-Z-]/", "-"), 0, 100))
  # AgentCore reads the stage only when the target is created or updated, so tools went stale after every
  # redeploy. The deployment id in the description updates the target in place whenever the stage serves a new
  # deployment (a redeploy or a release switch), and AgentCore reads the stage again.
  description = format("%s(deployment %s)", each.value.description == null ? "" : "${each.value.description} ", aws_api_gateway_stage.this[each.key].deployment_id)

  target_configuration {
    mcp {
      api_gateway {
        rest_api_id = aws_api_gateway_rest_api.this.id
        stage       = aws_api_gateway_stage.this[each.key].stage_name

        api_gateway_tool_configuration {
          dynamic "tool_filter" {
            for_each = each.value.tool_filters

            content {
              filter_path = tool_filter.value.path
              methods     = tool_filter.value.methods
            }
          }

          dynamic "tool_override" {
            for_each = each.value.tool_overrides

            content {
              name        = tool_override.value.name
              path        = tool_override.value.path
              method      = tool_override.value.method
              description = tool_override.value.description
            }
          }
        }
      }
    }
  }

  # IAM: the gateway's role signs requests (the API's methods need AWS_IAM authorization and the role needs
  # execute-api:Invoke). API_KEY: AgentCore sends the key from an API key credential provider. NONE: neither.
  dynamic "credential_provider_configuration" {
    for_each = each.value.outbound_auth == "NONE" ? [] : [each.value.outbound_auth]

    content {
      dynamic "gateway_iam_role" {
        for_each = credential_provider_configuration.value == "IAM" ? [true] : []
        content {}
      }

      dynamic "api_key" {
        for_each = credential_provider_configuration.value == "API_KEY" ? [each.value.api_key] : []

        content {
          provider_arn              = api_key.value.provider_arn
          credential_location       = api_key.value.location
          credential_parameter_name = api_key.value.parameter_name
          credential_prefix         = api_key.value.prefix
        }
      }
    }
  }

  dynamic "metadata_configuration" {
    for_each = each.value.allowed_request_headers == null && each.value.allowed_query_parameters == null && each.value.allowed_response_headers == null ? [] : [true]

    content {
      allowed_request_headers  = each.value.allowed_request_headers
      allowed_query_parameters = each.value.allowed_query_parameters
      allowed_response_headers = each.value.allowed_response_headers
    }
  }
}

##########################
# Custom domain names
##########################
locals {
  domain_endpoint_type = { for name, domain in var.domain_names : name => coalesce(domain.endpoint_type, var.endpoint_type) }

  # API Gateway's base path mappings reject any slash, so "/" and "" map the API at the root of the domain and
  # slashes around a base path are removed ("/v1/" becomes "v1"). A base path with a slash inside
  # ("v1/orders") is a multi-level mapping, which only the API Gateway V2 API mapping resource can create.
  domain_mappings = merge([
    for stage, s in var.stages : {
      for m in s.domain_mappings : "${m.domain_name}/${m.base_path == null ? "" : trim(m.base_path, "/")}" => {
        stage          = stage
        domain_name    = m.domain_name
        base_path      = m.base_path == null ? "" : trim(m.base_path, "/")
        domain_name_id = m.domain_name_id
      }
    }
  ]...)

  domain_access_associations = merge([
    for name, domain in var.domain_names : {
      # Keyed by position: VPC endpoint IDs are often unknown until apply.
      for i, vpce in domain.vpc_endpoint_ids : "${name} ${i}" => { domain_name = name, vpc_endpoint_id = vpce }
    }
  ]...)
}

resource "aws_api_gateway_domain_name" "this" {
  for_each = var.domain_names

  region      = var.region
  domain_name = each.key

  # An ACM certificate is a regional_certificate_arn for REGIONAL domains and a certificate_arn for EDGE
  # (us-east-1) and PRIVATE ones. EDGE domains can use an IAM certificate instead; AWS refuses that for REGIONAL.
  certificate_arn          = local.domain_endpoint_type[each.key] != "REGIONAL" ? each.value.certificate_arn : null
  regional_certificate_arn = local.domain_endpoint_type[each.key] == "REGIONAL" ? each.value.certificate_arn : null
  certificate_name         = each.value.certificate_name
  certificate_body         = each.value.certificate_body
  certificate_chain        = each.value.certificate_chain
  certificate_private_key  = each.value.certificate_private_key

  security_policy                        = each.value.security_policy
  endpoint_access_mode                   = each.value.endpoint_access_mode
  ownership_verification_certificate_arn = each.value.ownership_verification_certificate_arn
  routing_mode                           = each.value.routing_mode
  # AWS stores "execute-api:/*" in a private domain's policy as the domain's ARN, which ends in an id that only
  # exists after the domain is created. Send an ARN that matches any id instead, or every plan shows the policy
  # changing back.
  policy = each.value.policy == null ? null : replace(each.value.policy, "\"execute-api:/*\"", format(
    "\"arn:%s:execute-api:%s:%s:/domainnames/%s+*\"",
    local.execution_arn_parts[1], local.execution_arn_parts[3], local.execution_arn_parts[4], each.key
  ))
  tags = merge(var.tags, each.value.tags)

  endpoint_configuration {
    types           = [local.domain_endpoint_type[each.key]]
    ip_address_type = each.value.ip_address_type
  }

  dynamic "mutual_tls_authentication" {
    for_each = each.value.mutual_tls_authentication == null ? [] : [each.value.mutual_tls_authentication]

    content {
      truststore_uri     = mutual_tls_authentication.value.truststore_uri
      truststore_version = mutual_tls_authentication.value.truststore_version
    }
  }
}

# Lets the given VPC endpoints reach a PRIVATE custom domain.
resource "aws_api_gateway_domain_name_access_association" "this" {
  for_each = local.domain_access_associations

  region                         = var.region
  domain_name_arn                = aws_api_gateway_domain_name.this[each.value.domain_name].arn
  access_association_source      = each.value.vpc_endpoint_id
  access_association_source_type = "VPCE"
  tags                           = var.tags
}

# Maps a stage to a domain at a single-level base path, or at the root. The domain is one created above or one
# created elsewhere.
resource "aws_api_gateway_base_path_mapping" "this" {
  for_each = { for key, m in local.domain_mappings : key => m if !strcontains(m.base_path, "/") }

  region      = var.region
  api_id      = aws_api_gateway_rest_api.this.id
  domain_name = try(aws_api_gateway_domain_name.this[each.value.domain_name].domain_name, each.value.domain_name)
  # PRIVATE domains are identified by their domain_name_id as well as their name.
  domain_name_id = each.value.domain_name_id != null ? each.value.domain_name_id : try(
    local.domain_endpoint_type[each.value.domain_name] == "PRIVATE" ? aws_api_gateway_domain_name.this[each.value.domain_name].domain_name_id : null, null
  )
  stage_name = aws_api_gateway_stage.this[each.value.stage].stage_name
  base_path  = each.value.base_path == "" ? null : each.value.base_path
}

# Maps a stage at a multi-level base path ("v1/orders"). AWS allows these on REGIONAL domains only.
resource "aws_apigatewayv2_api_mapping" "this" {
  for_each = { for key, m in local.domain_mappings : key => m if strcontains(m.base_path, "/") }

  region          = var.region
  api_id          = aws_api_gateway_rest_api.this.id
  domain_name     = try(aws_api_gateway_domain_name.this[each.value.domain_name].domain_name, each.value.domain_name)
  stage           = aws_api_gateway_stage.this[each.value.stage].stage_name
  api_mapping_key = each.value.base_path
}

# Sends requests on a domain to a stage by header or base path, for domains with a routing_mode that uses rules.
resource "aws_apigatewayv2_routing_rule" "this" {
  for_each = var.routing_rules

  region      = var.region
  domain_name = try(aws_api_gateway_domain_name.this[each.value.domain_name].domain_name, each.value.domain_name)
  priority    = each.value.priority

  action {
    invoke_api {
      api_id          = aws_api_gateway_rest_api.this.id
      stage           = try(aws_api_gateway_stage.this[each.value.stage].stage_name, each.value.stage)
      strip_base_path = each.value.strip_base_path
    }
  }

  dynamic "condition" {
    for_each = length(each.value.base_paths) > 0 ? [each.value.base_paths] : []

    content {
      match_base_paths {
        any_of = condition.value
      }
    }
  }

  dynamic "condition" {
    for_each = length(each.value.headers) > 0 ? [each.value.headers] : []

    content {
      match_headers {
        dynamic "any_of" {
          for_each = condition.value

          content {
            header     = any_of.value.header
            value_glob = any_of.value.value_glob
          }
        }
      }
    }
  }
}

##########################
# Resource policy
##########################
resource "aws_api_gateway_rest_api_policy" "api" {
  # Only a null check, so a policy built from values known after apply (jsonencode) still plans.
  count = var.rest_api_policy == null ? 0 : 1

  region      = var.region
  rest_api_id = aws_api_gateway_rest_api.this.id
  # AWS stores "execute-api:/..." resources as the API's full ARN, so send the full ARN; otherwise every plan
  # shows the policy changing back.
  policy = replace(var.rest_api_policy, "\"execute-api:/", "\"${aws_api_gateway_rest_api.this.execution_arn}/")
}

resource "aws_api_gateway_model" "this" {
  for_each = var.models

  region       = var.region
  rest_api_id  = aws_api_gateway_rest_api.this.id
  name         = each.key
  description  = each.value.description
  content_type = each.value.content_type
  schema       = each.value.schema
}
