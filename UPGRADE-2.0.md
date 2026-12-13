# Upgrading from 1.x to 2.0.0

2.0.0 needs Terraform 1.7 or later and AWS provider 6.53.0 or later. Upgrade the module and the provider in the
same step: 1.x does not support provider 6.x, and 2.0.0 does not support provider 5.x.

The upgrade moves your resources in the state; done as below, nothing in AWS is replaced except deployments
(the stages switch to a new one in the same apply). It was checked on seven APIs created with 1.6.0, with custom
domains, WAF, API keys, releases and a `PRIVATE` API.

## Steps

1. **Rewrite the module call** with the 2.0.0 inputs (see [Inputs](#inputs) below and the
   [examples](examples)).

2. **Write the state moves.** 2.0.0 keys stages, WAF associations, custom domains and base path mappings by name
   instead of by position. Terraform cannot work that out on its own; without the moves it destroys and
   recreates them, which for a custom domain is an outage and usually a new DNS target. With the 1.x state:

   ```sh
   terraform state pull | python3 upgrade-to-2.0.py > moved-2.0.tf
   ```

   [`upgrade-to-2.0.py`](scripts/upgrade-to-2.0.py) is in `scripts/` (Python 3.8 or later, standard library
   only). Put `moved-2.0.tf` next to the module call. Under Terragrunt, use `terragrunt state pull` and put the
   file next to `terragrunt.hcl`. With several module calls in one state, add `--module module.<name>`.

3. **Run the `terraform state rm` commands** the script prints, if any (under Terragrunt, `terragrunt state rm`).
   They remove the extra 1.x copies of the resource policy from the state and change nothing in AWS. With a
   1.5.x or 1.6.x state and two or more stages, Terraform cannot forget them in the same apply that replaces
   the deployments: the plan works, but the apply stops with `Error: Cycle` before changing anything.

4. **Upgrade the provider**: `terraform init -upgrade`.

5. **Plan, and read the plan.** Expected:
   - `aws_api_gateway_account.this` will be removed from the state, not destroyed. The region's logging role
     stays as it is. See [Account settings](#account-settings).
   - Stages, custom domains, base path mappings and WAF associations "moved from" their numbered addresses.
   - The resource policy and the access log group moved inside the module.
   - The deployment replaced, any other 1.x deployments destroyed, and the stages updated to the new deployment
     (and their "Deployed on" description).
   - Tags added to the stages, domain names, usage plans, API keys and log group, if you set `tags`.

   If the plan destroys a custom domain, a base path mapping or a WAF association, stop: a move is missing.

6. **Apply**, then plan again: it should show no changes. You can delete `moved-2.0.tf` afterwards.

## Inputs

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

Outputs:

| 1.x | 2.0.0 |
|---|---|
| `api_gateway_rest_api_stage_arn`, `_id`, `_invoke_url`, `_execution_arn`, `_web_acl` (first stage) | `stages["<name>"].arn`, `.id`, `.invoke_url`, `.execution_arn`, `.web_acl_arn` |
| `aws_api_gateway_domain_name` (sensitive, REGIONAL ACM domains only) | `domain_names["<domain>"]`: `regional_domain_name`, `regional_zone_id`, `cloudfront_domain_name`, `cloudfront_zone_id`, `domain_name_id`, `arn` |

## What else changes

- **Account settings.** 1.x set the region's API Gateway logging role in every module call. 2.0.0 forgets it
  without destroying it, so the role stays set. With AWS provider 6.x, destroying that setting resets the
  region's role for every API there, so 2.0.0 manages it only with `manage_account_settings = true`. Turn that on
  in one place per region, if at all.
- **Cache cluster.** Off unless a stage sets `cache_cluster_enabled = true`. 1.x turned it on by default.
- **Method settings.** Settings left out are not sent, so AWS's defaults apply to new method settings: caching
  off with a 300-second TTL, authorization required to invalidate the cache, and a warning header for
  unauthorized invalidation requests. Values already set on existing method settings stay as they are.
- **Deployments.** All stages serve one deployment instead of one each, and it is replaced only when the API
  changes (`redeploy_on_every_apply = true` restores redeploying on every apply).
- **Resource policy.** One per API. Removing a stage no longer deletes the policy.
- **Tags.** `tags` now goes on every resource that takes tags, not only the REST API.
