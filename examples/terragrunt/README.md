# Terragrunt examples

The same examples as [../terraform](../terraform), as Terragrunt units. They share one [root.hcl](root.hcl), which each unit includes with a labeled `include` block:

| Unit | What it shows |
|---|---|
| [basic](basic) | One stage, no custom domain. |
| [complete](complete) | Two stages, method settings, usage plan and API key, model, resource policy, WAF, X-Ray, access logging; custom domains and canary as options. |
| [private](private) | A `PRIVATE` API that only accepts requests through one VPC endpoint. |
| [releases](releases) | Named releases (1.6.0+): release to dev, promote to prod, roll back. |

Replace the placeholder ARNs (`111111111111`) with your own, or wire them from other units with `dependency` blocks.

The units fetch the module with `git::git@github.com:...?ref=<version>` (SSH). Where no SSH key is set up for GitHub (for example on some CI runners), use `git::https://github.com/adamwshero/terraform-aws-api-gateway.git//.?ref=<version>` instead.

Terragrunt 1.x runs OpenTofu (`tofu`) by default. To run Terraform, set `TG_TF_PATH`:

```sh
cd basic
export TG_TF_PATH=terraform
terragrunt plan
terragrunt apply
```

## Notes

- The module manages the region's API Gateway account settings: `cloudwatch_role_arn` becomes the region's API Gateway logging role, replacing any role already set there.
- Older layouts use an `include` block without a label and a root `terragrunt.hcl`. Terragrunt 1.x warns about both, and a root `terragrunt.hcl` will become an error in a future version.
- To pin versions, set `terragrunt_version_constraint` and `terraform_version_constraint` in your own `root.hcl`. The module only sets minimum versions.
