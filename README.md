[![SWUbanner](https://raw.githubusercontent.com/vshymanskyy/StandWithUkraine/main/banner2-direct.svg)](https://github.com/vshymanskyy/StandWithUkraine/blob/main/docs/README.md)

![Terraform](https://cloudarmy.io/tldr/images/tf_aws.jpg)
<br>
<br>
<br>
<br>
![GitHub tag (latest by date)](https://img.shields.io/github/v/tag/adamwshero/terraform-aws-api-gateway?color=lightgreen&label=latest%20tag%3A&style=for-the-badge)
<br>
<br>

# terraform-aws-api-gateway (V1)

Terraform module to create [Amazon API Gateway (v1)](https://aws.amazon.com/api-gateway/) resources.

Amazon API Gateway is a fully managed service that makes it easy for developers to create, publish, maintain, monitor, and secure APIs at any scale. APIs act as the "front door" for applications to access data, business logic, or functionality from your backend services. Using API Gateway, you can create RESTful APIs and WebSocket APIs that enable real-time two-way communication applications. API Gateway supports containerized and serverless workloads, as well as web applications.
<br>

Build RESTful APIs optimized for serverless workloads and HTTP backends using HTTP APIs. HTTP APIs are the best choice for building APIs that only require API proxy functionality. If your APIs require API proxy functionality and API management features in a single solution, API Gateway also offers REST APIs.
<br>

> **Upgrading from 1.x?** 2.0.0 has breaking changes, and upgrades are supported from 1.6.0 only. Follow the [2.0.0 upgrade guide](UPGRADE-2.0.md): a before and after module call, a script that writes the state moves, what the plan should show, and troubleshooting.

## Module Capabilities

### New in 2.0.0

- **AI agents (Amazon Bedrock AgentCore)**: a stage's `mcp_target` offers its operations to AI agents as MCP tools through an AgentCore gateway, with IAM or API key authorization. The tools follow the API on every redeploy.
- **Stages keyed by name, with their own settings**: stage variables, cache, X-Ray, canary, release, method settings, WAF and custom domain mappings per stage. Removing or reordering a stage no longer touches the others.
- **Private custom domain names**, with a resource policy and VPC endpoint associations.
- **Routing rules** for custom domains: route requests to a stage by header or base path.
- **Multi-level base paths** such as `v1/orders`, and several stages on one domain at different base paths.
- **Execution log delivery** to your own CloudWatch Logs, S3 or Firehose destination, with events up to 1 MB.
- **Dual-stack (IPv6)** and **enhanced TLS security policies** for the API and its custom domains.
- **Mutual TLS to the backend**: a stage's `client_certificate_id` takes an ACM certificate ARN.
- **More REST API settings**: binary media types, response compression, API key source, turning off the default endpoint, VPC endpoint IDs, OpenAPI import parameters.
- **Usage plans and API keys**: per-method throttles, product codes, key values, descriptions and customer IDs.
- **`region`**: manage the resources in another region without a second provider configuration (AWS provider 6.x).
- **Safer defaults**: no cache cluster unless asked (it is billed by the hour), method settings keep AWS's defaults, redeploys only when the API changes, one resource policy per API, and the region's account settings left alone unless `manage_account_settings = true`.
- **AWS provider 6.x** (6.60.0 or later) and Terraform 1.7 or later.

See [CHANGELOG.md](CHANGELOG.md) for the full list.

### Everything the module does

- Uses OpenAPI 3.x Specification
- Stages keyed by name, each with its own settings: stage variables, cache, X-Ray, canary, method settings, WAF, client certificate, custom domain mappings
- Keeps named releases, so a stage can roll back to or be promoted to an earlier deployment (`releases`)
- Redeploys only when the API changes (or on every apply, if you ask)
- Custom domain names (`REGIONAL`, `EDGE`, `PRIVATE`) with base path mappings, multi-level base paths (`v1/orders`), routing rules by header or base path, mutual TLS, TLS security policies and dual-stack (IPv6)
- Private custom domain names with VPC endpoint associations
- Exposes stages to AI agents as MCP tools through an Amazon Bedrock AgentCore gateway (`mcp_target`)
- Access logs, and execution logs delivered to your own CloudWatch Logs, S3 or Firehose destination (up to 1 MB per event)
- Models, usage plans (with per-method throttles), API keys, resource policy
- Dual-stack (IPv4 and IPv6) and enhanced TLS security policies for the API's own endpoint
- WAF integration per stage
- VPC Endpoints for `PRIVATE` type API's, and VPC Link integrations defined in the OpenAPI definition
- Leaves the region's API Gateway account settings alone unless asked (`manage_account_settings`)
- `region` to manage the resources in another region (AWS provider 6.x)
  <br>

## Distributed Architecture Example Using PrivateLink (Preferred for public API's)

![](assets/public-api-distributed-model.png)

## Distributed Architecture Example Without PrivateLink (Preferred for private API's)

- COMING SOON...
<!-- ![](assets/public-api-distributed-model-private-api.png) -->

## Assumptions

- Public API Scenario
  - You already have Network Load Balancer (NLB) with an IP type target group created if you are creating an API using the `regional` or `edge` deployment type.
  - You already have VPC Link setup and configured to point to your internal Network Load Balancer (NLB) if you are creating an API using the `regional` or `edge` deployment type.
  - You have already configured a VPC endpoint(s) that your NLB is using as targets if you are creating an API using the `regional` or `edge` deployment type. That VPC endpoint is connected to a VPC Endpoint Service in the same account or another account. (see architecture diagram)
- Logging
  - Access logs and execution logs need the region's API Gateway logging role, an account setting shared by every API in the region. Set it once per region, with this module (`manage_account_settings = true` and `cloudwatch_role_arn`) or elsewhere.
  <br>

## Usage

- The definition of the API is managed using the OpenAPI 3.x standard and is contained in a openapi.yaml file. This file contains the paths, authorization integrations, VPC Link integrations, responses, authorizers, etc. The goal is to configure as much of the API in this .yaml as possible and use Terraform or Terragrunt to manage the broader context of API Gateway. This approach also reduces greatly the amount of Terraform resources that need to be created/managed.
- The resources below are defined in the OpenAPI specification instead of Terraform. To configure them, use the [AWS OpenAPI Extensions from the developer guide](https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-swagger-extensions.html). This includes integration settings such as response streaming (`responseTransferMode`) and private integrations with an Application Load Balancer.

  ```
  aws_api_gateway_resource
  aws_api_gateway_method
  aws_api_gateway_method_response
  aws_api_gateway_integration
  aws_api_gateway_integration_response
  aws_api_gateway_gateway_response
  aws_api_gateway_authorizer
  aws_api_gateway_request_validator
  ```

- The API is redeployed when `openapi_definition`, `put_rest_api_mode`, `rest_api_policy`, `models`, `binary_media_types`, `minimum_compression_size`, `api_key_source` or `redeployment_triggers` change, so a plan with no changes is clean. Set `redeploy_on_every_apply = true` to redeploy on every apply, as 1.4.x did.
- This module was initially built to suit a public REST API over Private Link and as such, depended on a Network Load Balancer (NLB) to function with VPC Link. You can choose to remove this dependency for private API's not using the `regional` or `edge` deployment type.
- Upgrading from 1.6.0 (the only supported starting point): see [UPGRADE-2.0.md](UPGRADE-2.0.md).
  <br>

## Special Notes

- (Merge Mode)
  - When importing Open API Specifications with the `body` argument, by default the API Gateway REST API will be replaced with the Open API Specification thus removing any existing methods, resources, integrations, or endpoints. Endpoint mutations are asynchronous operations, and race conditions with DNS are possible. To overcome this limitation, use the `put_rest_api_mode` attribute and set it to `merge`.
  - Using `put_rest_api_mode` = `merge` when importing the OpenAPI Specification, the AWS control plane WILL NOT delete all existing literal properties that are not explicitly set in the OpenAPI definition. Impacted API Gateway properties: ApiKeySourceType, BinaryMediaTypes, Description, EndpointConfiguration, MinimumCompressionSize, Name, Policy).
  - When using `put_rest_api_mode` = `merge`, and you rename/remove a resource in the body, that resource change WILL NOT be reflected in the console.
  - When using `put_rest_api_mode` = `overwrite`, the AWS APIGW console reflects all changes you make accurately. However, be aware of the warning issued by the provider about using `overwrite` mode. We have not experienced issues using it so far with this module and implementation but in tests, we have only toggled this mode when we are renaming resource paths or removing resources from the body altogether.
- (PRIVATE Type API Endpoint)
  - A `PRIVATE` API needs a `rest_api_policy`; the module creates it before the first deployment. Set `vpc_endpoint_ids` to let those VPC endpoints call the API by its own DNS name.
- (Deployments)
  - All stages serve the API's one deployment, which is replaced when the API changes. With `releases`, each stage serves the release it names instead.
  - If something outside this module changes the API (for example resources added to it in your own configuration), add a value that changes with it to `redeployment_triggers`.
- (Method settings)
  - Settings left out of `method_settings` are not sent, so AWS's defaults apply. For caching that means authorization is required to invalidate the cache (`require_authorization_for_cache_control = true`) and unauthorized requests get a warning header (`SUCCEED_WITH_RESPONSE_HEADER`). Throttling left out is `-1`, no method-level limit.
- (Cache cluster)
  - A stage gets a cache cluster only with `cache_cluster_enabled = true`. Cache clusters are billed by the hour.
- (Canary)
  - Requests in a stage's canary share (`canary.percent_traffic`) see `canary.stage_variable_overrides`. Without `canary.release` the canary serves the same deployment as the stage; with it (and `releases`), it serves another release.
  - With access logging on, API Gateway writes canary requests to `<log_group_name>/Canary`, a log group it creates itself. Terraform does not manage it, so it stays after a destroy.
- (Account settings)
  - The region's API Gateway logging role is one setting shared by every API in the region. The module sets it only with `manage_account_settings = true`. With AWS provider 6.x, destroying that setting resets the region's role, so manage it in one place only.
- (WAF)
  - A stage takes `waf = { web_acl_arn = ... }`. It is an object so that the web ACL can be created in the same apply.
  <br>

## Custom Domains

Custom domains are created with `domain_names`, keyed by domain name. Stages are mapped to them, or to domains created elsewhere, with `domain_mappings`:

```hcl
  domain_names = {
    "api.example.com" = {
      certificate_arn = "arn:aws:acm:us-east-1:111111111111:certificate/..."
      security_policy = "TLS_1_2"
      ip_address_type = "dualstack"
    }
  }

  stages = {
    prod = { domain_mappings = [{ domain_name = "api.example.com" }] }                       # https://api.example.com/
    dev  = { domain_mappings = [{ domain_name = "api.example.com", base_path = "dev" }] }     # https://api.example.com/dev
    v1   = { domain_mappings = [{ domain_name = "legacy.example.com", base_path = "v1" }] }  # a domain created elsewhere
  }
```

- `base_path` `null`, `""` or `"/"` maps the stage at the root of the domain. A base path with a slash inside (`"v1/orders"`) is a multi-level mapping, which AWS allows on `REGIONAL` domains.
- `endpoint_type` of a domain defaults to the API's. An ACM certificate goes in `certificate_arn` (for `EDGE`, it must be in us-east-1). `EDGE` domains can also use an IAM certificate (`certificate_name`, `certificate_body`, `certificate_chain`, `certificate_private_key`); AWS refuses that for `REGIONAL`.
- The `domain_names` output has the targets for DNS alias records: `regional_domain_name` and `regional_zone_id`, or `cloudfront_domain_name` and `cloudfront_zone_id`.
- Private custom domains: set `endpoint_type = "PRIVATE"`, a `policy` and the `vpc_endpoint_ids` that may call it. See [examples/terraform/private](examples/terraform/private).
- Routing rules send requests on a domain to a stage by header or base path, before (or instead of) base path mappings:

```hcl
  domain_names = {
    "api.example.com" = { certificate_arn = "...", routing_mode = "ROUTING_RULE_THEN_BASE_PATH_MAPPING" }
  }
  routing_rules = {
    beta = { domain_name = "api.example.com", priority = 10, stage = "dev", headers = [{ header = "x-version", value_glob = "beta" }] }
  }
```

## Releases: Rollback and Promotion

By default the API has one deployment, replaced whenever the API changes, so there is nothing to roll back to. With `releases`, each name you list becomes a deployment that is kept until you remove the name, and each stage names the release it serves:

```hcl
  releases = ["2026-12-01", "2026-12-12"]
  stages = {
    dev  = { release = "2026-12-12" }
    prod = { release = "2026-12-01" }
  }
```

- To release, change the API and add a new name in the same apply. A release is a snapshot of the API taken when its name is added, so changing `openapi_definition` without adding a name changes nothing that the stages serve.
- To promote, point the next stage at the release the previous stage tested (`prod = { release = "2026-12-12" }`). Nothing is redeployed.
- To roll back, point a stage at an older release. Nothing is redeployed.
- To retire a release, remove its name. Stages that served it can be moved to another release in the same apply.
- For a canary of a new release, set `canary = { percent_traffic = 10, release = "2026-12-12" }` on a stage: that share of its requests goes to the named release.
- Every stage must name a release that is in `releases`; the plan fails otherwise.
- `redeploy_on_every_apply` and `redeployment_triggers` are ignored while `releases` is set. Setting `releases = []` goes back to one deployment for the API.

What a release does and does not capture:

- It captures the API definition and the resource policy as they are when it is created. Rolling back also rolls back the policy, and a policy change (for example blocking a caller) only takes effect for stages that serve a release created after the change.
- It does not capture stage settings (stage variables, cache, logging, method settings, throttling), WAF, API keys or usage plans. Those stay as they are when a stage moves between releases.
- Releases live in AWS, not in your code. If the Terraform state is lost or the REST API is recreated, every listed release is rebuilt from the current `openapi_definition`.

## AI Agents (Amazon Bedrock AgentCore)

A stage with an `mcp_target` becomes a target of an existing AgentCore gateway. AgentCore reads the stage's OpenAPI export and offers the operations selected by `tool_filters` to AI agents as MCP tools, named `<target name>___<operationId>`:

```hcl
  stages = {
    prod = {
      mcp_target = {
        gateway_identifier = aws_bedrockagentcore_gateway.this.gateway_id
        tool_filters       = [{ path = "/orders", methods = ["GET", "POST"] }]
        outbound_auth      = "IAM" # or "API_KEY" (with api_key = { provider_arn = ... }) or "NONE"
      }
    }
  }
```

- With `IAM`, the gateway signs its requests with its role: the API's methods need IAM authorization and the role needs `execute-api:Invoke` on the stage.
- The API must be `REGIONAL` or `EDGE` (not `PRIVATE`), in the same account and region as the gateway, with its default `execute-api` endpoint on. Methods behind a Cognito or Lambda authorizer cannot be called by the gateway, and proxy resources (`{proxy+}`) are not supported.
- Every operation needs an `operationId`, or a `tool_overrides` entry with a name.
- Give tools descriptions with `tool_overrides`: in testing, AgentCore did not take them from the OpenAPI definition (`summary` or `description`).
- AgentCore reads the stage only when the target is created or updated. The module updates the target whenever the stage serves a new deployment (a redeploy or a release switch), so the tools follow the API.
- See [examples/terraform/agentcore](examples/terraform/agentcore), which also creates the gateway and its role.

## Logging

- Access logs: set `access_log_format`. The module creates a log group (`log_group_name`, `log_group_retention_in_days`, `log_group_kms_key`) and every stage logs to it.
- Execution logs: set `logging_level` (`ERROR` or `INFO`) in a stage's `method_settings`. API Gateway writes them to its own log group, `API-Gateway-Execution-Logs_<api id>/<stage>`.
- To also deliver a stage's execution logs to your own destination (CloudWatch Logs, S3 or Firehose, with events up to 1 MB), create an `aws_cloudwatch_log_delivery_destination` and list its ARN in the stage's `execution_log_destination_arns`. API Gateway keeps writing them to its own log group as well.
- Both need the region's API Gateway logging role (see Assumptions).

## Upcoming/Recent Improvements

- <s>Want `aws_api_gateway_method_settings` to allow us to apply different method settings by stage and by method instead of choosing between the full override `*/*` or only a single method to manage (e.g. `{resource_path}/{http_method}`). Currently whatever the path is dictates all method settings for the stages that have been deployed. Method settings would be represented as a `map` just as we already do with api keys and usage plans.</s>
  - Fixed in 1.3.0 release
- <s>Want a usage_plan to accept many API keys as a `list(string)`. Currenly a usage plan has a 1:1 relationship with API keys. This should be expanded so that many API keys can be associated with a single usage plan in the event multiple external consumers have similar API needs. This will reduce the number of usage plans needed.</s>
  - Supported: give several `api_keys` entries the same `usage_plan` (checked in 1.5.0 with a unit test and in AWS).
- <s>Want the ability to create/enable VPC Link in this module since we're already consuming the Network Load Balancer (NLB) outputs when we are using the `regional` or `edge` deployment type</s>.
  - [Works well with our VPC Link module](https://registry.terraform.io/modules/adamwshero/api-gateway-vpc-link/aws/latest)

## The More You Know

- CloudWatch Alarms
  - For CloudWatch Cache Hit/Miss alarms to work, you must enable the cache cluster for the stage.
- NLB Health Checks
  - Ensure you are using the same availability zones from your NLB all the way to the target ALB where your service is running. Otherwise, you will see NLB targets (which are VPC endpint IP's) that are in an unhealthy state.
- NLB Target Groups
  - At the time of this writing, there is an open issue for NLB's specifically where you will only be able to have 1 target group for a listener in Terraform (e.g. 443). Because of this, we must deploy an NLB, & VPCLink for each API instead of having 1 NLB and many target groups for each API. [See this issue opened for the AWS CDK (is not a CDK issue alone)](https://github.com/aws/aws-cdk/issues/11943)
- VPCLink + Private Link
  _ In the case where we are using private link + VPC Link to connect a REST API to a target service, it is important to know that the integration URI needed for the API integration request needs to match the domain/cert that is being used at the ALB level closest to the target service. Do not point the integration URI to the network load balancer. If the ALB listener for the application has a cert attached for `_.nonprod.mycompany.com`, the integration URI for the API needs to also use that domain `(e.g. my-app.nonprod.mycompany.com)` to avoid a cert mismatch error.
  <br>

## Examples

Examples live in [examples/terraform](examples/terraform) (root configurations you can apply as written) and [examples/terragrunt](examples/terragrunt) (the same examples as Terragrunt units sharing one `root.hcl`):

| Example | Terraform | Terragrunt | What it shows |
|---|---|---|---|
| basic | [terraform/basic](examples/terraform/basic) | [terragrunt/basic](examples/terragrunt/basic) | One stage, no custom domain. The smallest working setup. |
| complete | [terraform/complete](examples/terraform/complete) | [terragrunt/complete](examples/terragrunt/complete) | Two stages with their own settings, usage plan and API key, model, resource policy, WAF on prod, X-Ray, dual-stack; logging (with execution log delivery), a custom domain with a routing rule, and the canary as options. |
| private | [terraform/private](examples/terraform/private) | [terragrunt/private](examples/terragrunt/private) | A `PRIVATE` API that only accepts requests through one VPC endpoint, with an optional private custom domain. |
| releases | [terraform/releases](examples/terraform/releases) | [terragrunt/releases](examples/terragrunt/releases) | Named releases: release to dev, promote to prod, roll back. |
| agentcore | [terraform/agentcore](examples/terraform/agentcore) | [terragrunt/agentcore](examples/terragrunt/agentcore) | The prod stage as MCP tools of an Amazon Bedrock AgentCore gateway. |

### Terraform

```hcl
module "api_gateway" {
  source  = "adamwshero/api-gateway/aws"
  version = "~> 2.0"

  api_name           = "my-api"
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${path.module}/openapi.yaml")

  stages = {
    dev  = { variables = { backend = "dev.internal.example.com" } }
    prod = { variables = { backend = "internal.example.com" }, xray_tracing_enabled = true }
  }
}
```

### Terragrunt

```hcl
include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=2.0.0"
}

inputs = {
  api_name           = "my-api"
  endpoint_type      = "REGIONAL"
  openapi_definition = file("${get_terragrunt_dir()}/openapi.yaml")
  stages             = { dev = {} }
  # ...the same inputs as the Terraform example
}
```

Where no SSH key is set up for GitHub (for example on some CI runners), use `git::https://github.com/adamwshero/terraform-aws-api-gateway.git//.?ref=2.0.0` instead. Terragrunt 1.x runs OpenTofu (`tofu`) by default. To run Terraform, set `TG_TF_PATH=terraform` or pass `--tf-path terraform`. Older layouts with an `include` block without a label and a root `terragrunt.hcl` still work, but Terragrunt warns about both.

## Tested Versions

The module sets only minimum versions: Terraform 1.7 (for `removed` blocks) and AWS provider 6.60.0 (the oldest version applied in AWS; it also has the fixes for REST API and AgentCore gateway target bugs the module would hit). Pin exact versions in your own configuration and lock file.

| Tool | Versions | How |
|---|---|---|
| Terraform | 1.17.3 | Unit tests; applies in an AWS account: upgrades from 1.6.0 of seven APIs (custom domains, WAF, API keys, releases, `PRIVATE`), and fresh installs of the examples |
| Terragrunt | 1.2.4 | `plan` of the `complete` unit against this branch, with Terraform 1.17.3 through `TG_TF_PATH` |
| Terraform | 1.7.5, 1.10.5 | CI: `terraform init` and `validate` of the whole repository as a root module, as Terragrunt runs it |
| Terraform | 1.7.5 | CI: `validate` on the oldest version `required_version` allows, with AWS provider 6.60.0 |
| AWS provider | 6.60.0, 6.75.0 | CI on every pull request, and the newest release every week; applies in an AWS account on 6.60.0 (fresh installs of `complete` and `agentcore`) and 6.75.0 (everything else) |
| Terragrunt | 1.2.4 | CI: `terragrunt hcl fmt --check` and `hcl validate` of every Terragrunt example |

## Supporting Articles & Documentation

- Working with AWS API Gateway Extensions to OpenAPI
  - https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-swagger-extensions.html
- AWS API Gateway Dimensions & Metrics
  - https://docs.aws.amazon.com/apigateway/latest/developerguide/api-gateway-metrics-and-dimensions.html
- OpenAPI Specification
  - https://github.com/OAI/OpenAPI-Specification
  - https://spec.openapis.org/oas/v3.1.0#openapi-specification
  - https://swagger.io/docs/specification/about/
- IAM Role & Policy requirements for CloudWatch Logging
  - https://docs.aws.amazon.com/apigateway/latest/developerguide/set-up-logging.html

<!-- DO NOT REMOVE THE LINE BELOW  Self generated TF DOCS -->
<!-- Generated with https://github.com/terraform-docs/terraform-docs
<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.7.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.60.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.60.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_api_gateway_account.settings](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_account) | resource |
| [aws_api_gateway_api_key.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_api_key) | resource |
| [aws_api_gateway_base_path_mapping.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_base_path_mapping) | resource |
| [aws_api_gateway_deployment.release](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_deployment) | resource |
| [aws_api_gateway_deployment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_deployment) | resource |
| [aws_api_gateway_domain_name.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_domain_name) | resource |
| [aws_api_gateway_domain_name_access_association.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_domain_name_access_association) | resource |
| [aws_api_gateway_method_settings.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_method_settings) | resource |
| [aws_api_gateway_model.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_model) | resource |
| [aws_api_gateway_rest_api.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_rest_api) | resource |
| [aws_api_gateway_rest_api_policy.api](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_rest_api_policy) | resource |
| [aws_api_gateway_stage.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_stage) | resource |
| [aws_api_gateway_usage_plan.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_usage_plan) | resource |
| [aws_api_gateway_usage_plan_key.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/api_gateway_usage_plan_key) | resource |
| [aws_apigatewayv2_api_mapping.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_api_mapping) | resource |
| [aws_apigatewayv2_routing_rule.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_routing_rule) | resource |
| [aws_bedrockagentcore_gateway_target.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/bedrockagentcore_gateway_target) | resource |
| [aws_cloudwatch_log_delivery.execution_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_delivery) | resource |
| [aws_cloudwatch_log_delivery_source.execution_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_delivery_source) | resource |
| [aws_cloudwatch_log_group.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudwatch_log_group) | resource |
| [aws_wafv2_web_acl_association.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/wafv2_web_acl_association) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_access_log_format"></a> [access\_log\_format](#input\_access\_log\_format) | (Optional) Format of the access log records, for example a JSON object of `$context` variables. When set, a CloudWatch log group is created and every stage logs to it. | `string` | `null` | no |
| <a name="input_api_key_source"></a> [api\_key\_source](#input\_api\_key\_source) | (Optional) Where API keys are read from: `HEADER` (the `x-api-key` header, the AWS default) or `AUTHORIZER` (a Lambda authorizer's `usageIdentifierKey`). | `string` | `null` | no |
| <a name="input_api_keys"></a> [api\_keys](#input\_api\_keys) | (Optional) API keys to create. `usage_plan` names the usage plan the key is added to. Leave `value` out to let AWS generate the key. | <pre>list(object({<br/>    name        = string<br/>    usage_plan  = optional(string)<br/>    key_type    = optional(string, "API_KEY")<br/>    description = optional(string)<br/>    enabled     = optional(bool, true)<br/>    value       = optional(string)<br/>    customer_id = optional(string)<br/>    tags        = optional(map(string), {})<br/>  }))</pre> | `[]` | no |
| <a name="input_api_name"></a> [api\_name](#input\_api\_name) | (Required) Name of the REST API. If importing an OpenAPI specification via the `body` argument, this corresponds to the `info.title` field. If the argument value is different than the OpenAPI value, the argument value will override the OpenAPI value. | `string` | n/a | yes |
| <a name="input_binary_media_types"></a> [binary\_media\_types](#input\_binary\_media\_types) | (Optional) Binary media types the API supports, for example `["image/png", "application/octet-stream"]`. Overrides `x-amazon-apigateway-binary-media-types` in the OpenAPI definition. | `list(string)` | `null` | no |
| <a name="input_client_name"></a> [client\_name](#input\_client\_name) | (Optional) Client name appended to every usage plan description ("<description> for <client\_name>."). | `string` | `null` | no |
| <a name="input_cloudwatch_role_arn"></a> [cloudwatch\_role\_arn](#input\_cloudwatch\_role\_arn) | (Optional) IAM role API Gateway uses to write execution logs to CloudWatch. Used only with `manage_account_settings = true`. | `string` | `null` | no |
| <a name="input_description"></a> [description](#input\_description) | (Optional) Description of the REST API. If importing an OpenAPI specification via the `body` argument, this corresponds to the `info.description` field. If the argument value is provided and is different than the OpenAPI value, the argument value will override the OpenAPI value. | `string` | `null` | no |
| <a name="input_disable_execute_api_endpoint"></a> [disable\_execute\_api\_endpoint](#input\_disable\_execute\_api\_endpoint) | (Optional) Turn off the default `execute-api` endpoint so the API can only be called through a custom domain. Must stay off for an AgentCore `mcp_target`. | `bool` | `null` | no |
| <a name="input_domain_names"></a> [domain\_names](#input\_domain\_names) | (Optional) Custom domain names to create, keyed by domain name. Map stages to them with `domain_mappings` in `stages`. Each value takes:<br/>- `endpoint_type`: `REGIONAL`, `EDGE` or `PRIVATE` (defaults to `endpoint_type` of the API)<br/>- `certificate_arn`: ACM certificate (for `EDGE`, in us-east-1), or for `EDGE` only an IAM certificate given as `certificate_name`, `certificate_body`, `certificate_chain` and `certificate_private_key`<br/>- `security_policy`, `endpoint_access_mode`, `ip_address_type`, `mutual_tls_authentication` (`truststore_uri`, `truststore_version`), `ownership_verification_certificate_arn`<br/>- `routing_mode`: `BASE_PATH_MAPPING_ONLY`, `ROUTING_RULE_THEN_BASE_PATH_MAPPING` or `ROUTING_RULE_ONLY` (see `routing_rules`)<br/>- `PRIVATE` domains: `policy` (who can call the domain) and `vpc_endpoint_ids` (VPC endpoints to associate)<br/>- `tags` | <pre>map(object({<br/>    endpoint_type                          = optional(string)<br/>    certificate_arn                        = optional(string)<br/>    certificate_name                       = optional(string)<br/>    certificate_body                       = optional(string)<br/>    certificate_chain                      = optional(string)<br/>    certificate_private_key                = optional(string)<br/>    security_policy                        = optional(string)<br/>    endpoint_access_mode                   = optional(string)<br/>    ip_address_type                        = optional(string)<br/>    ownership_verification_certificate_arn = optional(string)<br/>    mutual_tls_authentication = optional(object({<br/>      truststore_uri     = string<br/>      truststore_version = optional(string)<br/>    }))<br/>    routing_mode     = optional(string)<br/>    policy           = optional(string)<br/>    vpc_endpoint_ids = optional(list(string), [])<br/>    tags             = optional(map(string), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_endpoint_access_mode"></a> [endpoint\_access\_mode](#input\_endpoint\_access\_mode) | (Optional) Endpoint access mode for an enhanced `security_policy`: `BASIC` or `STRICT`. | `string` | `null` | no |
| <a name="input_endpoint_type"></a> [endpoint\_type](#input\_endpoint\_type) | (Optional) Endpoint type of the REST API: `EDGE`, `REGIONAL` or `PRIVATE`. Must be `REGIONAL` in non-Commercial partitions. For `PRIVATE`, consider `put_rest_api_mode = "merge"` so the endpoints and their Route 53 records are not deleted. | `string` | `"EDGE"` | no |
| <a name="input_fail_on_warnings"></a> [fail\_on\_warnings](#input\_fail\_on\_warnings) | (Optional) Fail the import of the OpenAPI definition when it has warnings. | `bool` | `null` | no |
| <a name="input_ip_address_type"></a> [ip\_address\_type](#input\_ip\_address\_type) | (Optional) IP address types that can call the API: `ipv4` or `dualstack` (IPv4 and IPv6). AWS defaults to `ipv4`. | `string` | `null` | no |
| <a name="input_log_group_kms_key"></a> [log\_group\_kms\_key](#input\_log\_group\_kms\_key) | (Optional) ARN of the KMS key used to encrypt the access logs. | `string` | `null` | no |
| <a name="input_log_group_name"></a> [log\_group\_name](#input\_log\_group\_name) | (Optional, Forces new resource) Name of the access log group. If omitted, Terraform assigns a random, unique name. | `string` | `null` | no |
| <a name="input_log_group_retention_in_days"></a> [log\_group\_retention\_in\_days](#input\_log\_group\_retention\_in\_days) | (Optional) Days to keep access log events: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653, or 0 to keep them forever. | `number` | `7` | no |
| <a name="input_manage_account_settings"></a> [manage\_account\_settings](#input\_manage\_account\_settings) | (Optional) Set the region's API Gateway account setting (the CloudWatch logging role used for execution logs) to `cloudwatch_role_arn`. It is one setting per region, shared by every API there. With AWS provider 6.x, destroying it resets the region's role, and so does turning this off later or destroying the module, so turn this on in one place only. | `bool` | `false` | no |
| <a name="input_minimum_compression_size"></a> [minimum\_compression\_size](#input\_minimum\_compression\_size) | (Optional) Minimum response size in bytes (0 to 10485760) to compress responses. `-1` turns off compression that was turned on before. | `number` | `null` | no |
| <a name="input_models"></a> [models](#input\_models) | (Optional) Models to create, keyed by model name. Each value takes `content_type` (for example `application/json`), `schema` (a JSON schema string) and an optional `description`. | <pre>map(object({<br/>    content_type = string<br/>    schema       = string<br/>    description  = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_openapi_definition"></a> [openapi\_definition](#input\_openapi\_definition) | (Required) YAML formatted definition file using OpenAPI 3.x specification. This definition contains all API configuration inputs. Any inputs used in Terraform will override inputs in the definition. | `string` | n/a | yes |
| <a name="input_parameters"></a> [parameters](#input\_parameters) | (Optional) Import parameters for the OpenAPI definition, for example `{ ignore = "documentation" }` or `{ basepath = "prepend" }`. | `map(string)` | `null` | no |
| <a name="input_put_rest_api_mode"></a> [put\_rest\_api\_mode](#input\_put\_rest\_api\_mode) | (Optional) Mode of the PutRestApi operation when importing an OpenAPI specification via the body argument (create or update operation). Valid values are `merge` and `overwrite`. If the argument value is provided and is different than the OpenAPI value, the argument value will override the OpenAPI value. | `string` | `"overwrite"` | no |
| <a name="input_redeploy_on_every_apply"></a> [redeploy\_on\_every\_apply](#input\_redeploy\_on\_every\_apply) | (Optional) Create a new deployment on every apply, as 1.4.x did. By default a deployment is created only when `openapi_definition`, `put_rest_api_mode`, `rest_api_policy`, `models`, `binary_media_types`, `minimum_compression_size`, `api_key_source` or `redeployment_triggers` change, so a plan with no changes is clean. | `bool` | `false` | no |
| <a name="input_redeployment_triggers"></a> [redeployment\_triggers](#input\_redeployment\_triggers) | (Optional) Extra values that force a new deployment when they change, for API changes made outside this module. Not used when `redeploy_on_every_apply` is `true`. | `map(string)` | `{}` | no |
| <a name="input_region"></a> [region](#input\_region) | (Optional) Region to manage every resource in. Defaults to the region of the AWS provider configuration. | `string` | `null` | no |
| <a name="input_releases"></a> [releases](#input\_releases) | (Optional) Names of releases to keep, for example `["2026-12-01", "2026-12-12"]`. Each name creates one deployment: a snapshot of the API taken when the name is added, kept until the name is removed. When set, every stage must name its `release`, nothing is deployed until a new name is added, and `redeploy_on_every_apply` and `redeployment_triggers` are ignored. | `list(string)` | `[]` | no |
| <a name="input_rest_api_policy"></a> [rest\_api\_policy](#input\_rest\_api\_policy) | (Optional) JSON resource policy for the API. `execute-api:/...` in a `Resource` is sent as the API's full ARN. A `PRIVATE` API needs one. The module creates one policy per API. | `string` | `null` | no |
| <a name="input_routing_rules"></a> [routing\_rules](#input\_routing\_rules) | (Optional) Routing rules for custom domains whose `routing_mode` uses them, keyed by a name of your choice. Each rule sends the requests it matches on `domain_name` to a stage of this API: `priority` (lowest first), `stage`, optional `strip_base_path`, and conditions `base_paths` (any of) and `headers` (any of `{ header, value_glob }`). A rule with both conditions needs both to match. | <pre>map(object({<br/>    domain_name     = string<br/>    priority        = number<br/>    stage           = string<br/>    strip_base_path = optional(bool, false)<br/>    base_paths      = optional(list(string), [])<br/>    headers = optional(list(object({<br/>      header     = string<br/>      value_glob = string<br/>    })), [])<br/>  }))</pre> | `{}` | no |
| <a name="input_security_policy"></a> [security\_policy](#input\_security\_policy) | (Optional) TLS security policy of the API's default endpoint, for example `TLS_1_2` or one of the enhanced policies such as `SecurityPolicy_TLS13_1_3_2025_09`. Enhanced policies also need `endpoint_access_mode`. | `string` | `null` | no |
| <a name="input_stages"></a> [stages](#input\_stages) | (Optional) Stages to create, keyed by stage name. Every setting is per stage and optional:<br/>- `description`, `variables` (stage variables), `documentation_version`, `xray_tracing_enabled`, `tags`<br/>- `cache_cluster_enabled` (default `false`; a cache cluster is billed by the hour) and `cache_cluster_size` (default `"0.5"`)<br/>- `client_certificate_id`: an API Gateway client certificate ID, or an ACM certificate ARN for mutual TLS to the backend<br/>- `waf`: `{ web_acl_arn = ... }`, a WAFv2 web ACL (REGIONAL scope) to associate with the stage. An object, so the web ACL can be created in the same apply.<br/>- `release`: the release (see `releases`) the stage serves<br/>- `canary`: `percent_traffic`, `stage_variable_overrides`, `use_stage_cache`, and `release` to send the canary share to another release<br/>- `method_settings`: keyed by method path (`*/*` for every method, or `<resource path>/<METHOD>`, for example `orders/GET`). Settings left out are not sent, so AWS's defaults apply. Throttling left out is `-1` (no method-level limit).<br/>- `domain_mappings`: `{ domain_name, base_path, domain_name_id }`. `base_path` `null`, `""` or `"/"` maps the API at the root of the domain; a base path with a slash inside (`"v1/orders"`) needs a REGIONAL domain. `domain_name_id` is for a PRIVATE domain created outside this module.<br/>- `execution_log_destination_arns`: CloudWatch Logs delivery destination ARNs that also receive this stage's execution logs (up to 1 MB per event; API Gateway keeps writing them to its own log group too). Execution logging must be on (`logging_level` `ERROR` or `INFO` in `method_settings`).<br/>- `mcp_target`: expose the stage as MCP tools through an existing Amazon Bedrock AgentCore gateway. `gateway_identifier`, `tool_filters` (`path`, `methods`), optional `name`, `description`, `tool_overrides` (`name`, `path`, `method`, `description`: the way to give tools descriptions), `outbound_auth` (`IAM` (default), `API_KEY` with `api_key`, or `NONE`), `allowed_request_headers`, `allowed_query_parameters` and `allowed_response_headers`. The target is updated whenever the stage serves a new deployment, so AgentCore reads the API again. | <pre>map(object({<br/>    description           = optional(string)<br/>    variables             = optional(map(string), {})<br/>    cache_cluster_enabled = optional(bool, false)<br/>    cache_cluster_size    = optional(string, "0.5")<br/>    client_certificate_id = optional(string)<br/>    documentation_version = optional(string)<br/>    xray_tracing_enabled  = optional(bool, false)<br/>    tags                  = optional(map(string), {})<br/>    waf = optional(object({<br/>      web_acl_arn = string<br/>    }))<br/>    release = optional(string)<br/>    canary = optional(object({<br/>      percent_traffic          = optional(number)<br/>      stage_variable_overrides = optional(map(string), {})<br/>      use_stage_cache          = optional(bool, false)<br/>      release                  = optional(string)<br/>    }))<br/>    method_settings = optional(map(object({<br/>      metrics_enabled                            = optional(bool)<br/>      logging_level                              = optional(string)<br/>      data_trace_enabled                         = optional(bool)<br/>      throttling_burst_limit                     = optional(number, -1)<br/>      throttling_rate_limit                      = optional(number, -1)<br/>      caching_enabled                            = optional(bool)<br/>      cache_ttl_in_seconds                       = optional(number)<br/>      cache_data_encrypted                       = optional(bool)<br/>      require_authorization_for_cache_control    = optional(bool)<br/>      unauthorized_cache_control_header_strategy = optional(string)<br/>    })), {})<br/>    domain_mappings = optional(list(object({<br/>      domain_name    = string<br/>      base_path      = optional(string)<br/>      domain_name_id = optional(string)<br/>    })), [])<br/>    execution_log_destination_arns = optional(list(string), [])<br/>    mcp_target = optional(object({<br/>      gateway_identifier = string<br/>      name               = optional(string)<br/>      description        = optional(string)<br/>      tool_filters = list(object({<br/>        path    = string<br/>        methods = list(string)<br/>      }))<br/>      tool_overrides = optional(list(object({<br/>        name        = string<br/>        path        = string<br/>        method      = string<br/>        description = optional(string)<br/>      })), [])<br/>      outbound_auth = optional(string, "IAM")<br/>      api_key = optional(object({<br/>        provider_arn   = string<br/>        location       = optional(string, "HEADER")<br/>        parameter_name = optional(string, "x-api-key")<br/>        prefix         = optional(string)<br/>      }))<br/>      allowed_request_headers  = optional(list(string))<br/>      allowed_query_parameters = optional(list(string))<br/>      allowed_response_headers = optional(list(string))<br/>    }))<br/>  }))</pre> | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A map of tags to assign to every resource that takes tags. Tags set on a stage, domain name, usage plan or API key are merged on top. | `map(string)` | `{}` | no |
| <a name="input_usage_plans"></a> [usage\_plans](#input\_usage\_plans) | (Optional) Usage plans to create. `name` and `stages` are required; quota and throttle values are optional. `method_throttles` sets per-method limits keyed `"<stage> <resource path>/<METHOD>"`, for example `"prod /orders/GET"`. | <pre>list(object({<br/>    name         = string<br/>    description  = optional(string)<br/>    stages       = list(string)<br/>    burst_limit  = optional(number)<br/>    rate_limit   = optional(number)<br/>    quota_limit  = optional(number)<br/>    quota_offset = optional(number)<br/>    quota_period = optional(string)<br/>    method_throttles = optional(map(object({<br/>      burst_limit = optional(number)<br/>      rate_limit  = optional(number)<br/>    })), {})<br/>    product_code = optional(string)<br/>    tags         = optional(map(string), {})<br/>  }))</pre> | `[]` | no |
| <a name="input_vpc_endpoint_ids"></a> [vpc\_endpoint\_ids](#input\_vpc\_endpoint\_ids) | (Optional) VPC endpoint IDs that may call a `PRIVATE` API by its own DNS name (also needs a resource policy that allows them). | `list(string)` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_access_log_group_arn"></a> [access\_log\_group\_arn](#output\_access\_log\_group\_arn) | Arn of the access log group, or null without access\_log\_format. |
| <a name="output_api_gateway_rest_api_arn"></a> [api\_gateway\_rest\_api\_arn](#output\_api\_gateway\_rest\_api\_arn) | Arn of the REST API. |
| <a name="output_api_gateway_rest_api_execution_arn"></a> [api\_gateway\_rest\_api\_execution\_arn](#output\_api\_gateway\_rest\_api\_execution\_arn) | Execution Arn of the REST API. |
| <a name="output_api_gateway_rest_api_id"></a> [api\_gateway\_rest\_api\_id](#output\_api\_gateway\_rest\_api\_id) | Id of the REST API. |
| <a name="output_api_gateway_rest_api_name"></a> [api\_gateway\_rest\_api\_name](#output\_api\_gateway\_rest\_api\_name) | Name of the REST API. |
| <a name="output_api_gateway_rest_api_root_resource_id"></a> [api\_gateway\_rest\_api\_root\_resource\_id](#output\_api\_gateway\_rest\_api\_root\_resource\_id) | Id of the REST API's root resource ("/"). |
| <a name="output_api_key_ids"></a> [api\_key\_ids](#output\_api\_key\_ids) | Id of each API key, keyed by name. |
| <a name="output_api_key_values"></a> [api\_key\_values](#output\_api\_key\_values) | Value of each API key, keyed by name. |
| <a name="output_deployment_id"></a> [deployment\_id](#output\_deployment\_id) | Id of the deployment every stage serves, or null with releases (see release\_deployment\_ids). |
| <a name="output_domain_names"></a> [domain\_names](#output\_domain\_names) | The custom domain names, keyed by domain name, with the targets for DNS alias records: regional\_domain\_name and regional\_zone\_id (REGIONAL) or cloudfront\_domain\_name and cloudfront\_zone\_id (EDGE). |
| <a name="output_mcp_target_ids"></a> [mcp\_target\_ids](#output\_mcp\_target\_ids) | AgentCore gateway target id of each stage with an mcp\_target, keyed by stage name. |
| <a name="output_release_deployment_ids"></a> [release\_deployment\_ids](#output\_release\_deployment\_ids) | Deployment id of each release, keyed by release name. |
| <a name="output_stages"></a> [stages](#output\_stages) | The stages, keyed by stage name: arn, id, invoke\_url, execution\_arn, web\_acl\_arn and deployment\_id. |
| <a name="output_usage_plan_ids"></a> [usage\_plan\_ids](#output\_usage\_plan\_ids) | Id of each usage plan, keyed by name. |
<!-- END_TF_DOCS -->
