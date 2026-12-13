# Upgrading to 2.0.0

This guide takes a 1.6.0 configuration (Terraform or Terragrunt) to 2.0.0 without replacing anything in AWS except
deployments. It was followed on seven APIs created with 1.6.0 (custom domains, WAF, API keys, releases and a
`PRIVATE` API): every stage, domain, mapping and WAF association was kept, and every endpoint kept answering.

> **Upgrades to 2.0.0 are supported from 1.6.0 only.** That is the path that was tested. On an earlier 1.x, upgrade
> to 1.6.0 first with the inputs you have (see the [CHANGELOG](CHANGELOG.md) for 1.5.0 and 1.6.0), apply, and check
> that a plan shows no changes. Then follow this guide. `scripts/upgrade-to-2.0.py` refuses to run without
> `--from 1.6.0`, and refuses state that is clearly older.

- [Before you start](#before-you-start)
- [1. Rewrite the module call](#1-rewrite-the-module-call)
- [2. Write the state moves](#2-write-the-state-moves)
- [3. Upgrade the provider and plan](#3-upgrade-the-provider-and-plan)
- [4. Apply and check](#4-apply-and-check)
- [Troubleshooting](#troubleshooting)
- [Input and output reference](#input-and-output-reference)
- [Behaviour changes](#behaviour-changes)

## Before you start

| You need | Why |
|---|---|
| Module version 1.6.0, applied, with a plan that shows no changes | The only supported starting point |
| Terraform 1.7 or later | 2.0.0 uses `removed` blocks |
| AWS provider 6.60.0 or later | The oldest provider 2.0.0 was tested with in AWS; 1.6.0 does not support provider 6.x, so the module and the provider move together |
| Python 3.8 or later | runs `scripts/upgrade-to-2.0.py` (standard library only) |
| A backup of the state | `terraform state pull > before-2.0.tfstate` |

Do one environment at a time, starting with the one you can afford to break. The upgrade itself takes a few minutes;
reading the plan carefully is the important part.

## 1. Rewrite the module call

Every stage setting moved into a `stages` map keyed by stage name, custom domains into a `domain_names` map keyed by
domain name, and a few switches went away because resources are now created when their inputs are set. A typical
1.x call and its 2.0.0 version:

<table>
<tr><th>1.x</th><th>2.0.0</th></tr>
<tr><td>

```hcl
module "api" {
  source  = "adamwshero/api-gateway/aws"
  version = "~> 1.6"

  api_name           = "orders"
  endpoint_type      = "REGIONAL"
  openapi_definition = file("openapi.yaml")

  stage_names           = ["dev", "prod"]
  stage_variables       = { backend = "internal" }
  cache_cluster_enabled = false
  xray_tracing_enabled  = true

  method_settings = {
    "dev */*"  = { logging_level = "INFO" }
    "prod */*" = { logging_level = "ERROR" }
  }

  enable_waf = true
  waf_acl    = aws_wafv2_web_acl.this.arn

  create_api_domain_name = true
  domain_names = ["dev.example.com", "api.example.com"]
  certificate_type       = "ACM"
  domain_certificate_arn = var.certificate_arn

  log_group_name      = "/aws/apigateway/orders"
  access_log_format   = jsonencode({ id = "$context.requestId" })
  cloudwatch_role_arn = var.cloudwatch_role_arn

  create_usage_plan = true
  enable_api_key    = true
  usage_plans = [{
    name = "partners", description = "Partners",
    burst_limit = 20, rate_limit = 10,
    quota_limit = 10000, quota_offset = 0,
    quota_period = "MONTH", stages = ["dev", "prod"]
  }]
  api_keys = [{
    name = "acme", key_type = "API_KEY",
    usage_plan = "partners"
  }]

  rest_api_policy = local.policy
}
```

</td><td>

```hcl
module "api" {
  source  = "adamwshero/api-gateway/aws"
  version = "~> 2.0"

  api_name           = "orders"
  endpoint_type      = "REGIONAL"
  openapi_definition = file("openapi.yaml")

  stages = {
    dev = {
      variables            = { backend = "internal" }
      xray_tracing_enabled = true
      method_settings      = { "*/*" = { logging_level = "INFO" } }
      waf                  = { web_acl_arn = aws_wafv2_web_acl.this.arn }
      domain_mappings      = [{ domain_name = "dev.example.com" }]
    }
    prod = {
      variables            = { backend = "internal" }
      xray_tracing_enabled = true
      method_settings      = { "*/*" = { logging_level = "ERROR" } }
      waf                  = { web_acl_arn = aws_wafv2_web_acl.this.arn }
      domain_mappings      = [{ domain_name = "api.example.com" }]
    }
  }

  domain_names = {
    "dev.example.com" = { certificate_arn = var.certificate_arn }
    "api.example.com" = { certificate_arn = var.certificate_arn }
  }

  log_group_name    = "/aws/apigateway/orders"
  access_log_format = jsonencode({ id = "$context.requestId" })

  # Only if this module should keep setting the region's logging role:
  # manage_account_settings = true
  # cloudwatch_role_arn     = var.cloudwatch_role_arn

  usage_plans = [{
    name = "partners", description = "Partners",
    burst_limit = 20, rate_limit = 10,
    quota_limit = 10000, quota_offset = 0,
    quota_period = "MONTH", stages = ["dev", "prod"]
  }]
  api_keys = [{ name = "acme", usage_plan = "partners" }]

  rest_api_policy = local.policy
}
```

</td></tr>
</table>

Things to watch while you rewrite:

- **Stage settings are per stage now.** Settings that 1.x applied to every stage have to be repeated in each stage (a
  `for` expression or a `local` keeps that short), but dev and prod can now differ.
- **Method settings keys lose the stage prefix**: `"dev */*"` becomes `"*/*"` inside `stages.dev.method_settings`.
- **Domains are keyed by name**, and each stage says which domain and base path it is mapped to. A domain created
  elsewhere needs only the `domain_mappings` entry.
- **`waf` is an object** (`{ web_acl_arn = ... }`), so the web ACL can be created in the same apply.
- **`cloudwatch_role_arn` alone does nothing now.** Add `manage_account_settings = true` only if this module call
  should own the region's logging role (see [Behaviour changes](#behaviour-changes)).
- **Removed inputs fail fast** with `Unsupported argument`: delete them (see the
  [reference](#input-and-output-reference)).
- **Outputs**: `api_gateway_rest_api_stage_invoke_url` and the other first-stage outputs become
  `module.api.stages["<name>"].invoke_url` and so on; `aws_api_gateway_domain_name` becomes `domain_names`.

The [examples](examples) are complete, working 2.0.0 configurations to copy from.

### Terragrunt

Change the source ref and the `inputs` in the same way:

```hcl
terraform {
  source = "git::git@github.com:adamwshero/terraform-aws-api-gateway.git//.?ref=2.0.0"
}

inputs = {
  # the same inputs as the 2.0.0 module block above
}
```

## 2. Write the state moves

2.0.0 keys stages, WAF associations, custom domains and base path mappings by name instead of by position. Terraform
cannot work that out on its own: without `moved` blocks it destroys and recreates them, which for a custom domain is
an outage and usually a new DNS target. [`scripts/upgrade-to-2.0.py`](scripts/upgrade-to-2.0.py) writes the blocks
from your current state:

```sh
# Terraform: next to the module call
terraform state pull | python3 upgrade-to-2.0.py --from 1.6.0 > moved-2.0.tf

# Terragrunt: in the unit's folder, next to terragrunt.hcl
terragrunt state pull | python3 upgrade-to-2.0.py --from 1.6.0 > moved-2.0.tf
```

With several calls of this module in one state, run it once per call with `--module module.<name>`.

**Then run the `terraform state rm` commands it prints, if any** (`terragrunt state rm` under Terragrunt). They
appear for states with two or more stages, which kept one copy of the resource policy per stage. The commands
only remove the extra copies from the state; nothing changes in AWS. Skipping them makes the apply stop with
`Error: Cycle` (see [Troubleshooting](#troubleshooting)).

A generated file looks like this:

```hcl
moved {
  from = module.api.aws_api_gateway_stage.this[0]
  to   = module.api.aws_api_gateway_stage.this["dev"]
}

moved {
  from = module.api.aws_api_gateway_domain_name.regional_acm[1]
  to   = module.api.aws_api_gateway_domain_name.this["api.example.com"]
}

# Before the first plan with 2.0.0, remove the extra copies of the resource policy from the state
# (this changes nothing in AWS; use `terragrunt state rm` under Terragrunt):
#   terraform state rm 'module.api.aws_api_gateway_rest_api_policy.this[1]'
```

## 3. Upgrade the provider and plan

```sh
terraform init -upgrade
terraform plan -out=upgrade.tfplan
```

Under Terragrunt, `terragrunt init -upgrade` and `terragrunt plan -out=upgrade.tfplan`. Read the plan before you
apply it. Expected:

| In the plan | Why |
|---|---|
| `aws_api_gateway_account.this` will no longer be managed by Terraform | Forgotten, not destroyed: the region's logging role stays set |
| Stages, domain names, base path mappings, WAF associations: "has moved to" (or "moved from") their named addresses | The moves from step 2 |
| `aws_api_gateway_rest_api_policy.api[0]` and `aws_cloudwatch_log_group.this[0]` moved | The module moves these itself |
| `aws_api_gateway_deployment.this[0]` replaced, other deployments destroyed | All stages now share one deployment; it is redeployed once |
| Stages updated in place: `deployment_id`, `description`, tags | They switch to the new deployment |
| Tags added to domains, usage plans, API keys and the log group | `tags` now applies to every resource that takes tags |

**Stop if the plan destroys or replaces a domain name, a base path mapping, a WAF association or a stage**: a move is
missing. Check that `moved-2.0.tf` is next to the module call and was generated from this state.

## 4. Apply and check

```sh
terraform apply upgrade.tfplan
terraform plan   # should say: No changes.
```

Call each stage (and each custom domain) once. A stage can take up to a minute to serve the new deployment. Keep
`moved-2.0.tf` until every environment that shares this configuration has been upgraded; it is harmless afterwards
and can then be deleted.

## Troubleshooting

**`Error: Cycle` during apply** (mentions `rest_api_policy.this[1] (forget)`): the extra policy copies are still in
the state. Nothing was changed. Run the `terraform state rm` commands from step 2 and plan again. This affects
states with two or more stages.

**The plan destroys a custom domain, mapping, WAF association or stage**: a `moved` block is missing. Regenerate
`moved-2.0.tf` from the state of this environment, and check the `--module` address.

**`Unsupported argument`** for an input: it was removed in 2.0.0. See the [reference](#input-and-output-reference).

**`upgrade-to-2.0.py: error: the following arguments are required: --from`**, or **"its state is older than
1.3.0"**: the state must come from 1.6.0. Upgrade to 1.6.0 and apply first, then run the script with
`--from 1.6.0`.

**`Invalid for_each argument` with a WAF ARN**: pass the web ACL as `waf = { web_acl_arn = ... }`, not as a string.

**`CloudWatch Logs role ARN must be set in account settings`** when logging is on: the region has no API Gateway
logging role. Set `manage_account_settings = true` with `cloudwatch_role_arn` in one module call for that region, or
set the role elsewhere.

**Caching stopped**: 1.x turned on a cache cluster by default. Set `cache_cluster_enabled = true` on the stages
that should keep one.

**`Unsupported Terraform Core version` or a provider version conflict**: 2.0.0 needs Terraform 1.7+ and AWS provider
6.60.0+. Run `terraform init -upgrade`, and update any `required_providers` constraint in your own code that caps the
provider below 6.

## Input and output reference

| 1.x | 2.0.0 |
|---|---|
| `stage_names = ["dev", "prod"]` | `stages = { dev = {}, prod = {} }` |
| `stage_description`, `stage_variables`, `documentation_version`, `client_certificate_id`, `xray_tracing_enabled` | Per stage: `description`, `variables`, `documentation_version`, `client_certificate_id`, `xray_tracing_enabled` |
| `cache_cluster_enabled` (default `true`), `cache_cluster_size` | Per stage: `cache_cluster_enabled` (default `false`), `cache_cluster_size` |
| `enable_canary`, `percent_traffic`, `stage_variable_overrides`, `use_stage_cache` | Per stage: `canary = { percent_traffic, stage_variable_overrides, use_stage_cache }` |
| `stage_releases = { dev = "r1" }`, `canary_release` | Per stage: `release = "r1"`, `canary = { release = ... }` |
| `method_settings = { "dev */*" = { ... } }` | `stages = { dev = { method_settings = { "*/*" = { ... } } } }` |
| `enable_waf`, `waf_acl` | Per stage: `waf = { web_acl_arn = ... }` |
| `create_api_domain_name = true`, `domain_names = [...]`, `certificate_type`, `domain_certificate_arn`, `domain_certificate_name`, `iam_certificate_*`, `mutual_tls_authentication` | `domain_names = { "api.example.com" = { certificate_arn = ..., mutual_tls_authentication = ... } }`, and per stage `domain_mappings = [{ domain_name = "api.example.com" }]` |
| `create_api_domain_name = false` with `domain_names` (existing domains) | Per stage `domain_mappings = [{ domain_name = "..." }]` only |
| `domain_base_path` | `base_path` in each `domain_mappings` entry |
| `create_rest_api_policy`, `rest_api_policy` | `rest_api_policy` (leave it out, or `null`, for no policy) |
| `cloudwatch_role_arn` | `manage_account_settings = true` and `cloudwatch_role_arn`, only if the module should set the region's logging role |
| `create_usage_plan`, `enable_api_key` | Removed: plans and keys are created when listed. Keys have `enabled` (default `true`). |
| `usage_plans`, `api_keys` | Same shape; every field except `name` and `stages` (plans) or `name` (keys) is optional |
| `access_log_format` (required) | Optional: leave it out for no access logs and no log group |
| `redeploy_on_every_apply` (default `true`) | Default `false`: redeploy when the API changes |
| `api_key_name`, `api_key_description`, `metrics_enabled`, `logging_level`, `data_trace_enabled`, `throttling_burst_limit`, `throttling_rate_limit`, `caching_enabled`, `cache_ttl_in_seconds`, `cache_data_encrypted`, `require_authorization_for_cache_control`, `unauthorized_cache_control_header_strategy`, `limit`, `offset`, `period`, `burst_limit`, `rate_limit` | Removed. They were never used. |

| 1.x output | 2.0.0 output |
|---|---|
| `api_gateway_rest_api_stage_arn`, `_id`, `_invoke_url`, `_execution_arn`, `_web_acl` (first stage) | `stages["<name>"].arn`, `.id`, `.invoke_url`, `.execution_arn`, `.web_acl_arn` |
| `aws_api_gateway_domain_name` (sensitive, REGIONAL ACM domains only) | `domain_names["<domain>"]`: `regional_domain_name`, `regional_zone_id`, `cloudfront_domain_name`, `cloudfront_zone_id`, `domain_name_id`, `arn` |
| (none) | `deployment_id`, `release_deployment_ids`, `usage_plan_ids`, `api_key_ids`, `api_key_values` (sensitive), `access_log_group_arn`, `mcp_target_ids`, `api_gateway_rest_api_root_resource_id` |

## Behaviour changes

- **Account settings.** 1.x set the region's API Gateway logging role in every module call. 2.0.0 forgets it without
  destroying it, so the role stays set. With AWS provider 6.x, destroying that setting resets the region's role for
  every API there, so 2.0.0 manages it only with `manage_account_settings = true`. Turn that on in one place per
  region, if at all; turning it off later resets the role too.
- **Cache cluster.** Off unless a stage sets `cache_cluster_enabled = true`. 1.x turned it on by default.
- **Method settings.** Settings left out are not sent, so AWS's defaults apply to new method settings: caching off
  with a 300-second TTL, authorization required to invalidate the cache, and a warning header for unauthorized
  invalidation requests. Values already set on existing method settings stay as they are.
- **Deployments.** All stages serve one deployment instead of one each, and it is replaced only when the API changes
  (`redeploy_on_every_apply = true` restores redeploying on every apply).
- **Resource policy.** One per API. Removing a stage no longer deletes the policy.
- **Tags.** `tags` now goes on every resource that takes tags, not only the REST API.
