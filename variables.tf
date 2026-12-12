variable "tags" {
  description = "A map of tags to assign to resources."
  type        = map(string)
  default     = {}
}
#####################
# REST API Variables
#####################
variable "api_name" {
  description = "(Required) Name of the REST API. If importing an OpenAPI specification via the `body` argument, this corresponds to the `info.title` field. If the argument value is different than the OpenAPI value, the argument value will override the OpenAPI value."
  type        = string
  default     = null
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
  description = "(Optional) Mode of the PutRestApi operation when importing an OpenAPI specification via the body argument (create or update operation). Valid values are merge and overwrite. If unspecificed, defaults to overwrite (for backwards compatibility). This corresponds to the x-amazon-apigateway-put-integration-method extension. If the argument value is provided and is different than the OpenAPI value, the argument value will override the OpenAPI value."
  type        = string
  default     = "overwrite"
}

variable "endpoint_type" {
  description = "(Required) List of endpoint types. This resource currently only supports managing a single value. Valid values: `EDGE`, `REGIONAL` or `PRIVATE`. If unspecified, defaults to `EDGE`. Must be declared as `REGIONAL` in non-Commercial partitions. If set to `PRIVATE` recommend to set put_rest_api_mode = merge to not cause the endpoints and associated Route53 records to be deleted. Refer to the documentation for more information on the difference between edge-optimized and regional APIs."
  type        = string
  default     = "EDGE"
}

##################################
# API Gateway Deployment Settings
##################################
variable "redeploy_on_every_apply" {
  description = "(Optional) Create a new deployment on every apply, as in 1.4.x. Set to `false` to create one only when `openapi_definition`, `put_rest_api_mode`, `rest_api_policy`, `models` or `redeployment_triggers` change, so a plan with no changes is clean. The default will become `false` in 2.0.0."
  type        = bool
  default     = true
}

variable "redeployment_triggers" {
  description = "(Optional) Extra values that force a new deployment when they change, for API changes made outside this module. Only used when `redeploy_on_every_apply` is `false`."
  type        = map(string)
  default     = {}
}

variable "releases" {
  description = "(Optional) Names of releases to keep, for example `[\"2026-12-01\", \"2026-12-12\"]`. Each name creates one deployment: a snapshot of the API taken when the name is added, kept until the name is removed. When set, every stage must be listed in `stage_releases`, nothing is deployed until a new name is added, and `redeploy_on_every_apply` and `redeployment_triggers` are ignored."
  type        = list(string)
  default     = []
}

variable "stage_releases" {
  description = "(Optional) The release each stage serves when `releases` is set, for example `{ dev = \"2026-12-12\", prod = \"2026-12-01\" }`. Point a stage at an older release to roll back, or at the release another stage tested to promote it."
  type        = map(string)
  default     = {}
}

variable "canary_release" {
  description = "(Optional) With `releases` and `enable_canary` set, the release that the canary share of requests (`percent_traffic`) is sent to. Without it the canary uses the same deployment as the stage."
  type        = string
  default     = null
}

#############################
# API Gateway Stage Settings
#############################
variable "stage_names" {
  description = "(Required) Name of the stage(s)."
  type        = list(string)
  default     = null
}

variable "stage_description" {
  description = "(Optional) Description of the stage."
  type        = string
  default     = null
}

variable "documentation_version" {
  description = "(Optional) Version of the associated API documentation."
  type        = string
  default     = null
}

variable "cache_cluster_enabled" {
  description = "(Optional) Whether a cache cluster is enabled for the stage."
  type        = bool
  default     = true
}

variable "cache_cluster_size" {
  description = "(Optional) Size of the cache cluster for the stage, if enabled. Allowed values include `0.5`, `1.6`, `6.1`, `13.5`, `28.4`, `58.2`, `118` and `237`."
  type        = number
  default     = 0.5
}

variable "percent_traffic" {
  description = "(Optional) Percent 0.0 - 100.0 of traffic to divert to the canary deployment."
  type        = number
  default     = null
}

variable "enable_canary" {
  description = "(Optional) Whether to use the values supplied for the canary and stage_variable_overrides or not."
  type        = bool
  default     = false
}

variable "stage_variable_overrides" {
  description = "(Optional) Map of overridden stage variables (including new variables) for the canary deployment."
  type        = any
  default     = {}
}

variable "use_stage_cache" {
  description = "(Optional) Whether the canary deployment uses the stage cache. Defaults to false."
  type        = bool
  default     = false
}

variable "client_certificate_id" {
  description = "(Optional) Identifier of a client certificate for the stage."
  type        = string
  default     = null
}

variable "stage_variables" {
  description = "(Optional) Map that defines the stage variables."
  type        = any
  default     = {}
}

variable "xray_tracing_enabled" {
  description = "(Optional) Whether active tracing with X-ray is enabled. Defaults to false."
  type        = bool
  default     = false
}
variable "access_log_format" {
  description = "(Required) Formatting and values recorded in the logs. For more information on configuring the log format rules visit the AWS documentation"
  type        = string
}

variable "models" {
  description = "(Optional) Models to create, keyed by model name. Each value takes `content_type` (for example `application/json`), `schema` (a JSON schema string) and an optional `description`."
  type        = any
  default     = {}
}

########################################
# API Gateway Method Settings Variables
########################################
variable "method_settings" {
  description = "Stage method settings"
  type        = any
  default     = {}
}

variable "metrics_enabled" {
  description = "(Optional) Whether Amazon CloudWatch metrics are enabled for this method."
  type        = string
  default     = true
}

variable "logging_level" {
  description = "(Optional) Logging level for this method, which effects the log entries pushed to Amazon CloudWatch Logs. The available levels are OFF, ERROR, and INFO."
  type        = string
  default     = "INFO"
}

variable "data_trace_enabled" {
  description = "(Optional) Whether data trace logging is enabled for this method, which effects the log entries pushed to Amazon CloudWatch Logs."
  type        = bool
  default     = false
}

variable "throttling_burst_limit" {
  description = "(Optional) Throttling burst limit. Default: -1 (throttling disabled)."
  type        = number
  default     = -1
}

variable "throttling_rate_limit" {
  description = "(Optional) Throttling rate limit. Default: -1 (throttling disabled)."
  type        = number
  default     = -1
}

variable "caching_enabled" {
  description = "(Optional) Whether responses should be cached and returned for requests. A cache cluster must be enabled on the stage for responses to be cached."
  type        = bool
  default     = true
}

variable "cache_ttl_in_seconds" {
  description = "(Optional) Time to live (TTL), in seconds, for cached responses. The higher the TTL, the longer the response will be cached."
  type        = number
  default     = 300
}

variable "cache_data_encrypted" {
  description = "(Optional) Whether the cached responses are encrypted."
  type        = bool
  default     = false
}

variable "require_authorization_for_cache_control" {
  description = "(Optional) Whether authorization is required for a cache invalidation request."
  type        = bool
  default     = true
}

variable "unauthorized_cache_control_header_strategy" {
  description = "(Optional) How to handle unauthorized requests for cache invalidation. The available values are `FAIL_WITH_403`, `SUCCEED_WITH_RESPONSE_HEADER`, `SUCCEED_WITHOUT_RESPONSE_HEADER`."
  type        = string
  default     = "SUCCEED_WITH_RESPONSE_HEADER"
}

################################
# API Gateway API Key Variables
################################
variable "enable_api_key" {
  description = "(Optional) Whether the API key can be used by callers. Defaults to `false`."
  type        = bool
  default     = false
}

variable "api_key_name" {
  description = "(Required) Name of the API key."
  type        = string
  default     = null
}

variable "api_key_description" {
  description = "(Optional) API key description. Defaults to `Managed by Terraform`."
  type        = string
  default     = null
}

###################################
# API Gateway Usage Plan Variables
###################################
variable "create_usage_plan" {
  description = "Allows creation of a usage plan. (Requires `var.enable_api_key = true`)"
  type        = bool
  default     = false
}

variable "usage_plans" {
  description = "Map of objects that define the usage plan to be created."
  type = list(
    object({
      name         = string
      description  = string
      burst_limit  = number
      rate_limit   = number
      quota_limit  = number
      quota_offset = number
      quota_period = string
      stages       = list(string)
    })
  )
  default = [{
    burst_limit  = null
    description  = null
    name         = null
    quota_limit  = null
    quota_offset = null
    quota_period = null
    rate_limit   = null
    stages       = [null]
  }]
}

variable "api_keys" {
  description = "Map of objects that define the usage plan to be created."
  type = list(
    object({
      name       = string
      key_type   = string
      usage_plan = string
    })
  )
  default = [{
    key_type   = null
    name       = null
    usage_plan = null
  }]
}

variable "client_name" {
  description = "client name to use this api."
  type        = string
  default     = null
}

variable "limit" {
  description = "(Optional) - Maximum number of requests that can be made in a given time period."
  type        = number
  default     = 20
}

variable "offset" {
  description = "(Optional) - Number of requests subtracted from the given limit in the initial time period."
  type        = number
  default     = 2
}

variable "period" {
  description = "(Optional) - Time period in which the limit applies. Valid values are `DAY`, `WEEK` or `MONTH`."
  type        = string
  default     = "WEEK"
}

variable "burst_limit" {
  description = "(Optional) - The API request burst limit, the maximum rate limit over a time ranging from one to a few seconds, depending upon whether the underlying token bucket is at its full capacity."
  type        = number
  default     = 5
}

variable "rate_limit" {
  description = "(Optional) - The API request steady-state rate limit."
  type        = number
  default     = 10
}

##############################
# API Gateway domain variables
##############################

variable "create_api_domain_name" {
  description = "Whether to create API domain name resource."
  type        = bool
  default     = false
}

variable "domain_names" {
  description = <<-EOT
    Fully-qualified domain name(s) to register. The domain names to use for API Gateway - will use the index of stage_names to select the domain name.
    
    Usage modes:
    - Set to null or [] to skip custom domain configuration (use default AWS endpoint)
    - Provide list of domain names when create_api_domain_name = true to create new custom domains
    - Provide list of domain names when create_api_domain_name = false to use existing custom domains
  EOT
  type        = list(string)
  default     = null
  # Uncomment the lines below if using terraform version 1.9.x
  #  validation {
  #    condition = (
  #      var.domain_names == null ||
  #      length(coalesce(var.domain_names, [])) == 0 ||
  #      (var.create_api_domain_name == false && length(coalesce(var.domain_names, [])) > 0) ||
  #      (var.create_api_domain_name == true && length(coalesce(var.domain_names, [])) > 0)
  #    )
  #    error_message = "When using custom domains, domain_names must be provided as a non-empty list. Set domain_names to null or [] to skip custom domain configuration."
  #  }
}

variable "domain_base_path" {
  description = "(Optional) Path segment that must be prepended to the path when accessing the API via this mapping, for example `v1`. With `/` (the default) or an empty string, the API is exposed at the root of the given domain. Leading and trailing slashes are removed; API Gateway REST APIs do not allow a slash inside a base path."
  type        = string
  default     = "/"
}

variable "domain_certificate_arn" {
  description = "The ARN of an AWS-managed certificate that will be used by the endpoint for the domain name."
  type        = string
  default     = null
}

variable "mutual_tls_authentication" {
  description = "An Amazon S3 URL that specifies the truststore for mutual TLS authentication as well as version, keyed at uri and version"
  type        = map(string)
  default     = {}
}

variable "certificate_type" {
  description = "This resource currently only supports managing a single value. Valid values: `ACM` or `IAM`. If unspecified, defaults to `acm`. `IAM` (uploading the certificate body and key) only works with `EDGE` endpoints; AWS rejects it for `REGIONAL` (\"Uploading certificates is not supported for REGIONAL\"), so use `ACM` there."
  type        = string
  default     = "ACM"
}

variable "domain_certificate_name" {
  description = "Unique name to use when registering this certificate as an IAM server certificate. Conflicts with certificate_arn, regional_certificate_arn, and regional_certificate_name. Required if certificate_arn is not set."
  type        = string
  default     = null
}

variable "iam_certificate_body" {
  description = "Certificate issued for the domain name being registered, in PEM format. Only valid for EDGE endpoint configuration type. Conflicts with certificate_arn, regional_certificate_arn, and regional_certificate_name"
  type        = string
  default     = null
}

variable "iam_certificate_chain" {
  description = "Certificate for the CA that issued the certificate, along with any intermediate CA certificates required to create an unbroken chain to a certificate trusted by the intended API clients. Only valid for EDGE endpoint configuration type. Conflicts with certificate_arn, regional_certificate_arn, and regional_certificate_name."
  type        = string
  default     = null
}

variable "iam_certificate_private_key" {
  description = "Private key associated with the domain certificate given in certificate_body. Only valid for EDGE endpoint configuration type. Conflicts with certificate_arn, regional_certificate_arn, and regional_certificate_name."
  type        = string
  default     = null
}

##############################
# REST API Resource Policy
##############################
variable "create_rest_api_policy" {
  description = "Enables creation of the resource policy for a given API."
  type        = bool
  default     = true
}

variable "rest_api_policy" {
  description = "(Required) JSON formatted policy document that controls access to the API Gateway. For more information about building AWS IAM policy documents with Terraform, see the AWS IAM Policy Document Guide"
  type        = string
  default     = ""
}

################
# WAF Variables
################
variable "enable_waf" {
  description = "Enables associating existing WAF ACL to all stages."
  type        = bool
  default     = false
}
variable "waf_acl" {
  description = "(Required) The ID of the WAF Regional WebACL to create an association."
  type        = string
  default     = null
}

#######################
# CloudWatch Variables
#######################
variable "cloudwatch_role_arn" {
  description = "(Required) for the `api_gateway_account` resource."
  type        = string
  default     = null
}

variable "log_group_name" {
  description = "(Optional, Forces new resource) The name of the log group. If omitted, Terraform will assign a random, unique name."
  type        = string
  default     = null
}

variable "log_group_retention_in_days" {
  description = "(Optional) Specifies the number of days you want to retain log events in the specified log group. Possible values are: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653, and 0. If you select 0, the events in the log group are always retained and never expire."
  type        = string
  default     = 7
}

variable "log_group_kms_key" {
  description = "(Optional) The ARN of the KMS Key to use when encrypting log data. Please note, after the AWS KMS CMK is disassociated from the log group, AWS CloudWatch Logs stops encrypting newly ingested data for the log group. All previously ingested data remains encrypted, and AWS CloudWatch Logs requires permissions for the CMK whenever the encrypted data is requested."
  type        = string
  default     = null
}
