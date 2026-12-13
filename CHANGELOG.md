## 2.0.1 (December 13, 2026)

BUG:
  * With `manage_account_settings = true`, stages and method settings now wait for the region's logging role. Turning on access or execution logging in the same apply as the account setting could otherwise fail with "CloudWatch Logs role ARN must be set in account settings to enable logging", depending on the order Terraform happened to pick.

CHORE:
  * CI checks in the dependency graph that stages and method settings wait for `aws_api_gateway_account.settings`.

## 2.0.0 (December 12, 2026)

BREAKING CHANGES:
  * Requires Terraform >= 1.7 and AWS provider >= 6.60.0 (6.53.0 added the newest arguments the module sets; 6.58.0 and 6.60.0 fixed REST API and AgentCore gateway target bugs the module would hit).
  * Upgrades are supported from 1.6.0 only: on an earlier 1.x, upgrade to 1.6.0 and apply first. See [UPGRADE-2.0.md](UPGRADE-2.0.md); `scripts/upgrade-to-2.0.py --from 1.6.0` writes the state moves.
  * Stages are a map, `stages`, keyed by stage name, with every stage setting per stage: description, variables, cache, X-Ray, client certificate, canary, release, method settings, WAF and custom domain mappings. `stage_names` and the module-wide stage inputs are removed. Removing or reordering a stage no longer replaces the others.
  * Custom domains are a map, `domain_names`, keyed by domain name; stages are mapped to them with `domain_mappings`. Several stages can share a domain at different base paths.
  * The region's API Gateway account setting (logging role) is managed only with `manage_account_settings = true`. The 1.x copy is removed from the state without being destroyed: with provider 6.x, destroying it resets the region's role for every API there.
  * Defaults: no cache cluster unless a stage asks for one (it is billed by the hour); method settings left out keep AWS's defaults (for caching: authorization required to invalidate, warning header for unauthorized requests); redeploy only when the API changes.
  * Removed inputs: the 17 that were never used, plus `create_usage_plan`, `enable_api_key`, `create_rest_api_policy` and `create_api_domain_name` (resources are created when their inputs are set). `access_log_format` is optional.
  * Stage outputs are a map, `stages`; the domain output is `domain_names`, with the DNS alias targets.

FEATURE:
  * Amazon Bedrock AgentCore: a stage's `mcp_target` makes it a target of an existing AgentCore gateway, so AI agents can call the operations selected by `tool_filters` as MCP tools, with IAM or API key outbound authorization. The target is updated whenever the stage serves a new deployment, so the tools follow the API (AgentCore reads the stage only when the target changes). New `agentcore` example.
  * Private custom domain names: `policy` and `vpc_endpoint_ids` (access associations), and mappings by `domain_name_id`.
  * Routing rules for custom domains (`routing_rules`, `routing_mode`): route by header or base path.
  * Multi-level base paths (`v1/orders`) through API mappings.
  * Execution logs also delivered to your own CloudWatch Logs, S3 or Firehose destination (`execution_log_destination_arns`, events up to 1 MB). API Gateway keeps writing them to its own log group too.
  * Dual-stack (`ip_address_type`) and enhanced TLS security policies (`security_policy`, `endpoint_access_mode`) for the API and its custom domains; `ownership_verification_certificate_arn` for domains.
  * REST API settings: `binary_media_types`, `minimum_compression_size`, `api_key_source`, `disable_execute_api_endpoint`, `fail_on_warnings`, `parameters`, `vpc_endpoint_ids`.
  * Mutual TLS to the backend: a stage's `client_certificate_id` takes an ACM certificate ARN.
  * `region`, to manage the resources in another region (AWS provider 6.x).
  * Usage plans: per-method throttles (`method_throttles`), `product_code`, tags. API keys: `description`, `value`, `customer_id`, `enabled`, tags. Outputs for usage plan and API key ids, and API key values (sensitive).
  * `tags` on every resource that takes tags.

BUG:
  * One resource policy per API: removing a stage no longer deletes the API's policy until the next apply.
  * A web ACL, VPC endpoint or log destination created in the same apply no longer fails the plan with "Invalid for_each argument".
  * Routing rules send `strip_base_path = false` when it is left out, so plans stay clean.

CHORE:
  * Unit tests: 53 runs (stages, releases, domains, routing rules, log delivery, AgentCore, account settings, inputs created in the same apply), each checked to fail when the behaviour it covers is broken.
  * CI: unit tests and examples on AWS provider 6.60.0 and 6.75.0, and every week on the newest provider; validate on Terraform 1.7.5; tflint with every rule, unused declarations included; checks that `scripts/upgrade-to-2.0.py` writes the expected moves for a 1.6.0 state and refuses older ones.
  * Examples rewritten for 2.0.0, with the new `agentcore` example, in `examples/terraform` and `examples/terragrunt`.

NOTES:
  * Upgrading a state with two or more stages: run the `terraform state rm` commands that `scripts/upgrade-to-2.0.py` prints before the first apply. Otherwise the apply stops with "Error: Cycle" (Terraform cannot forget the extra policy copies in the same apply that replaces deployments); it changes nothing, and works once the commands have run.
  * AgentCore gateways reach only `REGIONAL` and `EDGE` APIs in the same account and region, through the default `execute-api` endpoint. In testing, tool descriptions came only from `tool_overrides`, not from the OpenAPI definition.

## 1.6.0 (December 12, 2026)

FEATURE:
  * New `releases`, `stage_releases` and `canary_release` inputs keep named deployments: a stage can roll back to or be promoted to an earlier release without redeploying, the deployment history stays in AWS, and a canary can send a share of requests to a different release. Without them nothing changes. See "Releases: Rollback and Promotion" in the README.
  * New `releases` example, in `examples/terraform/releases` and `examples/terragrunt/releases`: release to dev, promote to prod, and roll back.

NOTES:
  * A release captures the API definition and the resource policy when it is created, so rolling back also rolls back the policy. Stage settings, WAF, API keys and usage plans are not part of a release.

## 1.5.0 (December 12, 2026)

FEATURE:
  * Supports AWS provider `>= 5.75.0, < 6.0.0`. Provider 5.75.0 made `canary_settings.deployment_id` required on `aws_api_gateway_stage`, which is why 1.4.x pinned the provider below it. Ported from [#20](https://github.com/adamwshero/terraform-aws-api-gateway/pull/20) by davkar3n.
  * New `redeploy_on_every_apply` input (default `true`, the 1.4.x behaviour). Set it to `false` to redeploy only when `openapi_definition`, `put_rest_api_mode`, `rest_api_policy`, `models` or the new `redeployment_triggers` input change, so a plan with no changes is clean. The default becomes `false` in 2.0.0.

BUG:
  * Deployments wait for the resource policy, so a `PRIVATE` API no longer fails its first apply with "Private REST API doesn't have a resource policy attached to it" (#16).
  * Method settings wait for their stage instead of racing it on the first apply.
  * `create_usage_plan = true` with `enable_api_key = false` no longer fails with "Invalid index".
  * Stage outputs are `null` instead of an error when `stage_names = []`.
  * Method settings keys written as in the examples (`"dev /*/*"`) failed with "'/*/*' is not a valid method path". The leading slash is now removed.
  * Throttling left out of `method_settings` now defaults to `-1` (no method-level throttle) instead of `0`. The `0` was never sent to AWS, which kept the account limits, so every plan showed the throttle changing.
  * Custom domains with the default `domain_base_path` (`"/"`) failed at the base path mapping: API Gateway rejects a slash in a REST API base path. `"/"` and `""` now map the API at the root of the domain, and leading and trailing slashes are removed (`"/v1"` becomes `"v1"`).
  * Resource policies using `execute-api:/...` (as in the examples) are sent with the API's full ARN, which is how AWS stores them, so plans no longer show the policy changing every time.

CHORE:
  * Unit tests (`terraform test` with a mocked AWS provider, no AWS account needed) in `test/`, run with `-test-directory=test`. They are not in the default `tests/` folder because `terraform init` reads that folder when the module is the root module (as under Terragrunt), and Terraform 1.6 to 1.10 cannot parse the test files.
  * CI: fmt, validate and unit tests on AWS provider 5.75.0 and 5.100.0; `init` and `validate` of the whole repository on Terraform 1.5.7, 1.6.6 and 1.10.5; `validate` on Terraform 0.13.1; `validate` of every Terraform example; `terragrunt hcl fmt --check` and `hcl validate` of the Terragrunt examples.
  * Examples reorganized: `examples/terraform/{basic,complete,private}` (root configurations, each applied in an AWS account) and `examples/terragrunt/{basic,complete,private}` (the same examples as Terragrunt units sharing one `root.hcl`, with labeled `include` blocks; Terragrunt 1.x warns about the old layout). `complete` covers two stages, method settings, usage plan and API key, model, WAF, X-Ray, and optional custom domains and canary.
  * The earlier `examples/terraform` reference configuration and `examples/nodomainmode` are replaced by `terraform/complete` and `terraform/basic` (the no-custom-domain mode).
  * README: an Examples section, a Tested Versions table, and a note that Terragrunt 1.x runs OpenTofu unless `TG_TF_PATH` (or `--tf-path`) points at Terraform.
  * Removed the commented-out Terragrunt block from `versions.tf`; Terragrunt is not a provider.
  * CI runs tflint with every Terraform rule (`.tflint.hcl`). The 17 unused input variables are reported without failing until they are removed in 2.0.0.
  * Pull request template with a checklist (changelog, README, tests, examples, upgrade impact).
  * pre-commit pins terraform-docs to 0.25.1 (it used `latest`, so the README tables changed format whenever a new version shipped), and CI fails when the generated part of the README is out of date.
  * The `models` input has a description, and the usage plan name and description no longer use deprecated interpolation (same values; unit tests cover them).
  * The stage description takes "Deployed on" from the deployment's `created_date` instead of `timestamp()`.

NOTES:
  * Known issue (also in 1.4.x): the resource policy is created once per stage. Removing a stage destroys one copy, and that deletes the API's policy until the next `apply` puts it back. In between, a `PRIVATE` API refuses requests, and an API whose policy restricts callers (for example an IP allowlist) is open to everyone. Run `apply` twice when removing a stage. A fix needs Terraform 1.7, so it is planned for 2.0.0.
  * `certificate_type = "IAM"` with `endpoint_type = "REGIONAL"` cannot work: AWS rejects it ("Uploading certificates is not supported for REGIONAL"). Use `ACM` for regional custom domains. 2.0.0 will reject this combination up front.
  * Canary: the canary uses the same deployment as the stage. Requests in the canary share see `stage_variable_overrides`, so integrations that read stage variables can send that share to a different backend. It does not test a new API definition. With access logging on, API Gateway also creates a `<log_group_name>/Canary` log group that Terraform does not manage, so it stays after a destroy.
  * Version 1.4.1 on the Terraform Registry points at a commit that fails `terraform init` (`senitive` typo in outputs.tf). Use 1.4.2 or later. The git tag `1.4.1` points at the fixed commit.

## 1.4.2 (February 6, 2026)

BUG:
  * Added a no custom domain mode: set `domain_names = null` or `[]` to use the default AWS endpoint (#17, #18).

## 1.4.1 (Oct 8, 2025)

BUG:
  * Add sensitive annotation to aws_api_gateway_domain_name output

## 1.4.0 (May 19, 2025)

FEATURE:
  * Add base path mapping attribute for `aws_api_gateway_base_path_mapping` resource.
  * Add support for existing domains

CHORE:
  * Cleanup comments in main.tf
  * Reorganize base_path_mapping resources for readability.

## 1.3.0 (April 10, 2025)

FEATURE:
  * Supports many method settings & paths for each stage
  * Supports models
  * Add output for API Gateway domain name

CHORE:
  * Add tags to the API
  * Remove method path variable
  * Fix existing errors in examples & update examples

BUG:
  * Limit hashicorp/aws provider to `5.75.0` due to breaking changes using `5.76.0`
    * Error found for aws_api_gateway_stage: The argument "deployment_id" is required, but no definition was found.

## 1.2.0 (November 17, 2023)

FEATURE:
  * Supports custom domains for REGIONAL & EDGE endpoints
  * Supports optional resource policies

## 1.1.0 (November 10, 2023)

BUG:
  * Fixed issue invalid_index error for new deploys

## 1.0.8 (July 20, 2023)

CHORE:
  * Added sample architecture diagram for distributed model

## 1.0.7 (November 20, 2022)

BUG:
  * Fixed issue where canary couldn't be destroyed after being created.
  * Now we create the stage before it's destroyed.

FEATURE:
  * Added "Managed by Terraform" description to deployments.
  * Append "Deployed on {timestamp}" to stage descriptions.

CHORE:
  * Improved notes for the `aws_api_gateway_deployment` resource.
  * Updated README about `put_rest_api_mode` usage & known issues.

## 1.0.6 (November 1, 2022)

CHORE:
  * Removed Beta-Limited Support header from readme.

## 1.0.5 (November 1, 2022)

BUG:
  * Added option to disable canary given the current open issue.
  * Fixed usage plans and api key variables so the maps can be ommitted from input blocks if set to false.

CHORE:
  * Updated output descriptions for WAF and stage
  * Added examples for terraform and improved existing examples

## 1.0.4 (October 7, 2022)

BUG:

  * Fixed race condition with deployment vs stage under certain conditions.

## 1.0.3 (September 22, 2022)

CHORE:

  * Added all inputs/outputs in README
  * Set deployment to redeploy on timestamp
  * Removed unused variables
  * Updated example

## 1.0.2 (September 21, 2022)

CHORE:

  * Added support document links
  * Added special notes for merge mode
  * Expanded documentation on OpenAPI spec
  * Improved example

## 1.0.1 (September 19, 2022)

CHORE:

  * Improved README
  * Improved example

## 1.0.0 (September 17, 2022)

INITIAL:

  * Initial module creation
  * Updated README

