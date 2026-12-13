# Terraform examples

Each folder is a root configuration that can be applied as written (see its README). The same examples as Terragrunt units are in [../terragrunt](../terragrunt).

| Example | What it shows |
|---|---|
| [basic](basic) | One stage, no custom domain. The smallest working setup. |
| [complete](complete) | Two stages with their own settings, usage plan and API key, model, resource policy, WAF on prod, X-Ray, dual-stack; logging (with execution log delivery), a custom domain with a routing rule, and the canary as options. |
| [private](private) | A `PRIVATE` API that only accepts requests through one VPC endpoint, with an optional private custom domain. |
| [releases](releases) | Named releases: release to dev, promote to prod, roll back. |
| [agentcore](agentcore) | The prod stage as MCP tools of an Amazon Bedrock AgentCore gateway. |

None of them changes the region's API Gateway account settings unless you ask (`manage_account_settings` in `complete`).
