## What this changes

<!-- One or two sentences. Link the issue if there is one. -->

## Checklist

- [ ] `CHANGELOG.md` has an entry under the next version.
- [ ] If inputs or outputs changed, the README is regenerated (`pre-commit run -a`, or `terraform-docs markdown --lockfile=false --output-file README.md .`).
- [ ] New or changed variables have a `type` and a `description` (`tflint` passes).
- [ ] New behaviour has a unit test in `test/` (`terraform init -test-directory=test && terraform test -test-directory=test`).
- [ ] Examples in `examples/terraform` and `examples/terragrunt` still match the module.
- [ ] No new maximum version constraints for Terraform or the AWS provider (minimums only, unless a known breakage needs one).

## Upgrade impact

- [ ] Not breaking: an existing configuration upgraded to this change plans with no changes, or only expected ones.
- [ ] Breaking: described below, with migration steps.

<!--
Reviewers: for changes to resources, compare the plan of an existing deployment before and after this
change. Nothing other than aws_api_gateway_deployment may be replaced or destroyed unless it is
called out above.

If you applied this in AWS, say what you ran and what you checked.
-->
