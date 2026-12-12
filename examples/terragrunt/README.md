# Terragrunt example

The module as a Terragrunt unit, using the current Terragrunt layout: a [root.hcl](root.hcl) shared by every unit, and a unit ([api/terragrunt.hcl](api/terragrunt.hcl)) that includes it with a labeled `include` block.

Terragrunt 1.x runs OpenTofu (`tofu`) by default. To run Terraform, set `TG_TF_PATH`:

```sh
cd api
export TG_TF_PATH=terraform
terragrunt plan
terragrunt apply
```

## Notes

- Set `cloudwatch_role_arn` to a role API Gateway can use to write CloudWatch logs. The module sets it as the region's API Gateway logging role, replacing any role already set there.
- Older layouts use an `include` block without a label and a root `terragrunt.hcl`. Terragrunt 1.x warns about both, and a root `terragrunt.hcl` will become an error in a future version.
- To pin versions, set `terragrunt_version_constraint` and `terraform_version_constraint` in your own `root.hcl`. The module only sets minimum versions.
