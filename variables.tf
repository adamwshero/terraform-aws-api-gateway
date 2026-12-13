variable "tags" {
  description = "A map of tags to assign to every resource that takes tags. Tags set on a stage, domain name, usage plan or API key are merged on top."
  type        = map(string)
  default     = {}
}

variable "region" {
  description = "(Optional) Region to manage every resource in. Defaults to the region of the AWS provider configuration."
  type        = string
  default     = null
}

#####################
# REST API Variables
#####################
variable "api_name" {
  description = "(Required) Name of the REST API. If importing an OpenAPI specification via the `body` argument, this corresponds to the `info.title` field. If the argument value is different than the OpenAPI value, the argument value will override the OpenAPI value."
  type        = string
}

variable "description" {
  description = "(Optional) Description of the REST API. If importing an OpenAPI specification via the `body` argument, this corresponds to the `info.description` field. If the argument value is provided and is different than the OpenAPI value, the argument value will override the OpenAPI value."
  type        = string
  default     = null
}

variable "openapi_definition" {
  description = "(Required) YAML formatted definition file using OpenAPI 3.x specification. This definition contains all API configuration inputs. Any inputs used in Terraform will override inputs in the definition."
  type        = string
}

variable "put_rest_api_mode" {
  description = "(Optional) Mode of the PutRestApi operation when importing an OpenAPI specification via the body argument (create or update operation). Valid values are `merge` and `overwrite`. If the argument value is provided and is different than the OpenAPI value, the argument value will override the OpenAPI value."
  type        = string
  default     = "overwrite"

  validation {
    condition     = contains(["merge", "overwrite"], var.put_rest_api_mode)
    error_message = "put_rest_api_mode must be \"merge\" or \"overwrite\"."
  }
}

variable "endpoint_type" {
  description = "(Optional) Endpoint type of the REST API: `EDGE`, `REGIONAL` or `PRIVATE`. Must be `REGIONAL` in non-Commercial partitions. For `PRIVATE`, consider `put_rest_api_mode = \"merge\"` so the endpoints and their Route 53 records are not deleted."
  type        = string
  default     = "EDGE"

  validation {
    condition     = contains(["EDGE", "REGIONAL", "PRIVATE"], var.endpoint_type)
    error_message = "endpoint_type must be EDGE, REGIONAL or PRIVATE."
  }
}

variable "vpc_endpoint_ids" {
  description = "(Optional) VPC endpoint IDs that may call a `PRIVATE` API by its own DNS name (also needs a resource policy that allows them)."
  type        = list(string)
  default     = null
}

variable "ip_address_type" {
  description = "(Optional) IP address types that can call the API: `ipv4` or `dualstack` (IPv4 and IPv6). AWS defaults to `ipv4`."
  type        = string
  default     = null

  validation {
    condition     = var.ip_address_type == null || contains(["ipv4", "dualstack"], coalesce(var.ip_address_type, "ipv4"))
    error_message = "ip_address_type must be \"ipv4\" or \"dualstack\"."
  }
}

variable "security_policy" {
  description = "(Optional) TLS security policy of the API's default endpoint, for example `TLS_1_2` or one of the enhanced policies such as `SecurityPolicy_TLS13_1_3_2025_09`. Enhanced policies also need `endpoint_access_mode`."
  type        = string
  default     = null
}

variable "endpoint_access_mode" {
  description = "(Optional) Endpoint access mode for an enhanced `security_policy`: `BASIC` or `STRICT`."
  type        = string
  default     = null

  validation {
    condition     = var.endpoint_access_mode == null || contains(["BASIC", "STRICT"], coalesce(var.endpoint_access_mode, "BASIC"))
    error_message = "endpoint_access_mode must be \"BASIC\" or \"STRICT\"."
  }
}

variable "api_key_source" {
  description = "(Optional) Where API keys are read from: `HEADER` (the `x-api-key` header, the AWS default) or `AUTHORIZER` (a Lambda authorizer's `usageIdentifierKey`)."
  type        = string
  default     = null

  validation {
    condition     = var.api_key_source == null || contains(["HEADER", "AUTHORIZER"], coalesce(var.api_key_source, "HEADER"))
    error_message = "api_key_source must be \"HEADER\" or \"AUTHORIZER\"."
  }
}

variable "binary_media_types" {
  description = "(Optional) Binary media types the API supports, for example `[\"image/png\", \"application/octet-stream\"]`. Overrides `x-amazon-apigateway-binary-media-types` in the OpenAPI definition."
  type        = list(string)
  default     = null
}

variable "minimum_compression_size" {
  description = "(Optional) Minimum response size in bytes (0 to 10485760) to compress responses. `-1` turns off compression that was turned on before."
  type        = number
  default     = null
}

variable "disable_execute_api_endpoint" {
  description = "(Optional) Turn off the default `execute-api` endpoint so the API can only be called through a custom domain. Must stay off for an AgentCore `mcp_target`."
  type        = bool
  default     = null
}

variable "fail_on_warnings" {
  description = "(Optional) Fail the import of the OpenAPI definition when it has warnings."
  type        = bool
  default     = null
}

variable "parameters" {
  description = "(Optional) Import parameters for the OpenAPI definition, for example `{ ignore = \"documentation\" }` or `{ basepath = \"prepend\" }`."
  type        = map(string)
  default     = null
}

variable "models" {
  description = "(Optional) Models to create, keyed by model name. Each value takes `content_type` (for example `application/json`), `schema` (a JSON schema string) and an optional `description`."
  type = map(object({
    content_type = string
    schema       = string
    description  = optional(string)
  }))
  default = {}
}

##############################
# REST API Resource Policy
##############################
variable "rest_api_policy" {
  description = "(Optional) JSON resource policy for the API. `execute-api:/...` in a `Resource` is sent as the API's full ARN. A `PRIVATE` API needs one. The module creates one policy per API."
  type        = string
  default     = null

  validation {
    condition     = var.rest_api_policy == null || trimspace(coalesce(var.rest_api_policy, "-")) != ""
    error_message = "Use null, not an empty string, for an API without a resource policy."
  }
}

##################################
# API Gateway Deployment Settings
##################################
variable "redeploy_on_every_apply" {
  description = "(Optional) Create a new deployment on every apply, as 1.4.x did. By default a deployment is created only when `openapi_definition`, `put_rest_api_mode`, `rest_api_policy`, `models`, `binary_media_types`, `minimum_compression_size`, `api_key_source` or `redeployment_triggers` change, so a plan with no changes is clean."
  type        = bool
  default     = false
}

variable "redeployment_triggers" {
  description = "(Optional) Extra values that force a new deployment when they change, for API changes made outside this module. Not used when `redeploy_on_every_apply` is `true`."
  type        = map(string)
  default     = {}
}

variable "releases" {
  description = "(Optional) Names of releases to keep, for example `[\"2026-12-01\", \"2026-12-12\"]`. Each name creates one deployment: a snapshot of the API taken when the name is added, kept until the name is removed. When set, every stage must name its `release`, nothing is deployed until a new name is added, and `redeploy_on_every_apply` and `redeployment_triggers` are ignored."
  type        = list(string)
  default     = []
}

#############################
# API Gateway Stage Settings
#############################
variable "stages" {
  description = <<-EOT
    (Optional) Stages to create, keyed by stage name. Every setting is per stage and optional:
    - `description`, `variables` (stage variables), `documentation_version`, `xray_tracing_enabled`, `tags`
    - `cache_cluster_enabled` (default `false`; a cache cluster is billed by the hour) and `cache_cluster_size` (default `"0.5"`)
    - `client_certificate_id`: an API Gateway client certificate ID, or an ACM certificate ARN for mutual TLS to the backend
    - `waf`: `{ web_acl_arn = ... }`, a WAFv2 web ACL (REGIONAL scope) to associate with the stage. An object, so the web ACL can be created in the same apply.
    - `release`: the release (see `releases`) the stage serves
    - `canary`: `percent_traffic`, `stage_variable_overrides`, `use_stage_cache`, and `release` to send the canary share to another release
    - `method_settings`: keyed by method path (`*/*` for every method, or `<resource path>/<METHOD>`, for example `orders/GET`). Settings left out are not sent, so AWS's defaults apply. Throttling left out is `-1` (no method-level limit).
    - `domain_mappings`: `{ domain_name, base_path, domain_name_id }`. `base_path` `null`, `""` or `"/"` maps the API at the root of the domain; a base path with a slash inside (`"v1/orders"`) needs a REGIONAL domain. `domain_name_id` is for a PRIVATE domain created outside this module.
    - `execution_log_destination_arns`: CloudWatch Logs delivery destination ARNs that also receive this stage's execution logs (up to 1 MB per event; API Gateway keeps writing them to its own log group too). Execution logging must be on (`logging_level` `ERROR` or `INFO` in `method_settings`).
    - `mcp_target`: expose the stage as MCP tools through an existing Amazon Bedrock AgentCore gateway. `gateway_identifier`, `tool_filters` (`path`, `methods`), optional `name`, `description`, `tool_overrides` (`name`, `path`, `method`, `description`: the way to give tools descriptions), `outbound_auth` (`IAM` (default), `API_KEY` with `api_key`, or `NONE`), `allowed_request_headers`, `allowed_query_parameters` and `allowed_response_headers`. The target is updated whenever the stage serves a new deployment, so AgentCore reads the API again.
  EOT
  type = map(object({
    description           = optional(string)
    variables             = optional(map(string), {})
    cache_cluster_enabled = optional(bool, false)
    cache_cluster_size    = optional(string, "0.5")
    client_certificate_id = optional(string)
    documentation_version = optional(string)
    xray_tracing_enabled  = optional(bool, false)
    tags                  = optional(map(string), {})
    waf = optional(object({
      web_acl_arn = string
    }))
    release = optional(string)
    canary = optional(object({
      percent_traffic          = optional(number)
      stage_variable_overrides = optional(map(string), {})
      use_stage_cache          = optional(bool, false)
      release                  = optional(string)
    }))
    method_settings = optional(map(object({
      metrics_enabled                            = optional(bool)
      logging_level                              = optional(string)
      data_trace_enabled                         = optional(bool)
      throttling_burst_limit                     = optional(number, -1)
      throttling_rate_limit                      = optional(number, -1)
      caching_enabled                            = optional(bool)
      cache_ttl_in_seconds                       = optional(number)
      cache_data_encrypted                       = optional(bool)
      require_authorization_for_cache_control    = optional(bool)
      unauthorized_cache_control_header_strategy = optional(string)
    })), {})
    domain_mappings = optional(list(object({
      domain_name    = string
      base_path      = optional(string)
      domain_name_id = optional(string)
    })), [])
    execution_log_destination_arns = optional(list(string), [])
    mcp_target = optional(object({
      gateway_identifier = string
      name               = optional(string)
      description        = optional(string)
      tool_filters = list(object({
        path    = string
        methods = list(string)
      }))
      tool_overrides = optional(list(object({
        name        = string
        path        = string
        method      = string
        description = optional(string)
      })), [])
      outbound_auth = optional(string, "IAM")
      api_key = optional(object({
        provider_arn   = string
        location       = optional(string, "HEADER")
        parameter_name = optional(string, "x-api-key")
        prefix         = optional(string)
      }))
      allowed_request_headers  = optional(list(string))
      allowed_query_parameters = optional(list(string))
      allowed_response_headers = optional(list(string))
    }))
  }))
  default = {}

  validation {
    condition     = alltrue([for name in keys(var.stages) : can(regex("^[a-zA-Z0-9_-]{1,128}$", name))])
    error_message = "Stage names may only contain letters, numbers, hyphens and underscores (1 to 128 characters)."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.stages) : [
        for m in values(s.method_settings) : m.logging_level == null || contains(["OFF", "ERROR", "INFO"], coalesce(m.logging_level, "OFF"))
      ]
    ]))
    error_message = "method_settings logging_level must be OFF, ERROR or INFO."
  }

  validation {
    condition = alltrue(flatten([
      for s in values(var.stages) : [
        for m in values(s.method_settings) : m.unauthorized_cache_control_header_strategy == null || contains(
          ["FAIL_WITH_403", "SUCCEED_WITH_RESPONSE_HEADER", "SUCCEED_WITHOUT_RESPONSE_HEADER"],
          coalesce(m.unauthorized_cache_control_header_strategy, "FAIL_WITH_403")
        )
      ]
    ]))
    error_message = "unauthorized_cache_control_header_strategy must be FAIL_WITH_403, SUCCEED_WITH_RESPONSE_HEADER or SUCCEED_WITHOUT_RESPONSE_HEADER."
  }

  validation {
    condition = alltrue([
      for s in values(var.stages) : s.canary == null || try(s.canary.percent_traffic >= 0 && s.canary.percent_traffic <= 100, true)
    ])
    error_message = "canary percent_traffic must be between 0 and 100."
  }

  validation {
    condition = alltrue([
      for s in values(var.stages) : s.mcp_target == null || (
        contains(["IAM", "API_KEY", "NONE"], try(s.mcp_target.outbound_auth, "")) &&
        (try(s.mcp_target.outbound_auth, "") != "API_KEY" || try(s.mcp_target.api_key.provider_arn, null) != null) &&
        length(try(s.mcp_target.tool_filters, [])) > 0 &&
        alltrue([
          for f in try(s.mcp_target.tool_filters, []) : length(f.methods) > 0 && alltrue([
            for m in f.methods : contains(["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"], m)
          ])
        ])
      )
    ])
    error_message = "mcp_target needs at least one tool filter with methods from GET, POST, PUT, PATCH, DELETE, HEAD and OPTIONS; outbound_auth must be IAM, API_KEY or NONE, and API_KEY needs api_key.provider_arn."
  }

  validation {
    condition     = alltrue([for s in values(var.stages) : length(coalesce(try(s.mcp_target.description, null), "-")) <= 170])
    error_message = "mcp_target description must be 170 characters or less (the module adds the deployment id, and AgentCore allows 200)."
  }
}

#######################
# Access logging
#######################
variable "access_log_format" {
  description = "(Optional) Format of the access log records, for example a JSON object of `$context` variables. When set, a CloudWatch log group is created and every stage logs to it."
  type        = string
  default     = null
}

variable "log_group_name" {
  description = "(Optional, Forces new resource) Name of the access log group. If omitted, Terraform assigns a random, unique name."
  type        = string
  default     = null
}

variable "log_group_retention_in_days" {
  description = "(Optional) Days to keep access log events: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653, or 0 to keep them forever."
  type        = number
  default     = 7
}

variable "log_group_kms_key" {
  description = "(Optional) ARN of the KMS key used to encrypt the access logs."
  type        = string
  default     = null
}

#######################
# Account settings
#######################
variable "manage_account_settings" {
  description = "(Optional) Set the region's API Gateway account setting (the CloudWatch logging role used for execution logs) to `cloudwatch_role_arn`. It is one setting per region, shared by every API there. With AWS provider 6.x, destroying it resets the region's role, and so does turning this off later or destroying the module, so turn this on in one place only."
  type        = bool
  default     = false
}

variable "cloudwatch_role_arn" {
  description = "(Optional) IAM role API Gateway uses to write execution logs to CloudWatch. Used only with `manage_account_settings = true`."
  type        = string
  default     = null
}

##############################
# API Gateway domain variables
##############################
variable "domain_names" {
  description = <<-EOT
    (Optional) Custom domain names to create, keyed by domain name. Map stages to them with `domain_mappings` in `stages`. Each value takes:
    - `endpoint_type`: `REGIONAL`, `EDGE` or `PRIVATE` (defaults to `endpoint_type` of the API)
    - `certificate_arn`: ACM certificate (for `EDGE`, in us-east-1), or for `EDGE` only an IAM certificate given as `certificate_name`, `certificate_body`, `certificate_chain` and `certificate_private_key`
    - `security_policy`, `endpoint_access_mode`, `ip_address_type`, `mutual_tls_authentication` (`truststore_uri`, `truststore_version`), `ownership_verification_certificate_arn`
    - `routing_mode`: `BASE_PATH_MAPPING_ONLY`, `ROUTING_RULE_THEN_BASE_PATH_MAPPING` or `ROUTING_RULE_ONLY` (see `routing_rules`)
    - `PRIVATE` domains: `policy` (who can call the domain) and `vpc_endpoint_ids` (VPC endpoints to associate)
    - `tags`
  EOT
  type = map(object({
    endpoint_type                          = optional(string)
    certificate_arn                        = optional(string)
    certificate_name                       = optional(string)
    certificate_body                       = optional(string)
    certificate_chain                      = optional(string)
    certificate_private_key                = optional(string)
    security_policy                        = optional(string)
    endpoint_access_mode                   = optional(string)
    ip_address_type                        = optional(string)
    ownership_verification_certificate_arn = optional(string)
    mutual_tls_authentication = optional(object({
      truststore_uri     = string
      truststore_version = optional(string)
    }))
    routing_mode     = optional(string)
    policy           = optional(string)
    vpc_endpoint_ids = optional(list(string), [])
    tags             = optional(map(string), {})
  }))
  default = {}

  validation {
    condition = alltrue([
      for d in values(var.domain_names) : d.endpoint_type == null || contains(["EDGE", "REGIONAL", "PRIVATE"], coalesce(d.endpoint_type, "REGIONAL"))
    ])
    error_message = "domain_names endpoint_type must be EDGE, REGIONAL or PRIVATE."
  }

  validation {
    condition = alltrue([
      for d in values(var.domain_names) : d.routing_mode == null || contains(
        ["BASE_PATH_MAPPING_ONLY", "ROUTING_RULE_THEN_BASE_PATH_MAPPING", "ROUTING_RULE_ONLY"], coalesce(d.routing_mode, "BASE_PATH_MAPPING_ONLY")
      )
    ])
    error_message = "domain_names routing_mode must be BASE_PATH_MAPPING_ONLY, ROUTING_RULE_THEN_BASE_PATH_MAPPING or ROUTING_RULE_ONLY."
  }
}

variable "routing_rules" {
  description = "(Optional) Routing rules for custom domains whose `routing_mode` uses them, keyed by a name of your choice. Each rule sends the requests it matches on `domain_name` to a stage of this API: `priority` (lowest first), `stage`, optional `strip_base_path`, and conditions `base_paths` (any of) and `headers` (any of `{ header, value_glob }`). A rule with both conditions needs both to match."
  type = map(object({
    domain_name     = string
    priority        = number
    stage           = string
    strip_base_path = optional(bool, false)
    base_paths      = optional(list(string), [])
    headers = optional(list(object({
      header     = string
      value_glob = string
    })), [])
  }))
  default = {}
}

################################
# Usage plans and API keys
################################
variable "usage_plans" {
  description = "(Optional) Usage plans to create. `name` and `stages` are required; quota and throttle values are optional. `method_throttles` sets per-method limits keyed `\"<stage> <resource path>/<METHOD>\"`, for example `\"prod /orders/GET\"`."
  type = list(object({
    name         = string
    description  = optional(string)
    stages       = list(string)
    burst_limit  = optional(number)
    rate_limit   = optional(number)
    quota_limit  = optional(number)
    quota_offset = optional(number)
    quota_period = optional(string)
    method_throttles = optional(map(object({
      burst_limit = optional(number)
      rate_limit  = optional(number)
    })), {})
    product_code = optional(string)
    tags         = optional(map(string), {})
  }))
  default = []
}

variable "api_keys" {
  description = "(Optional) API keys to create. `usage_plan` names the usage plan the key is added to. Leave `value` out to let AWS generate the key."
  type = list(object({
    name        = string
    usage_plan  = optional(string)
    key_type    = optional(string, "API_KEY")
    description = optional(string)
    enabled     = optional(bool, true)
    value       = optional(string)
    customer_id = optional(string)
    tags        = optional(map(string), {})
  }))
  default = []
}

variable "client_name" {
  description = "(Optional) Client name appended to every usage plan description (\"<description> for <client_name>.\")."
  type        = string
  default     = null
}
