# Terraform examples

Each folder is a root configuration that can be applied as written (see its README). The same examples as Terragrunt units are in [../terragrunt](../terragrunt).

| Example | What it shows |
|---|---|
| [basic](basic) | One stage, no custom domain. The smallest working setup. |
| [complete](complete) | Two stages, method settings, usage plan and API key, model, resource policy, WAF, X-Ray, access logging; custom domains and canary as options. |
| [private](private) | A `PRIVATE` API that only accepts requests through one VPC endpoint. |
| [releases](releases) | Named releases (1.6.0+): release to dev, promote to prod, roll back. |
