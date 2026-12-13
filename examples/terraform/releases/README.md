# Releases example

Two stages (`dev`, `prod`) that serve named releases. A release is a snapshot of the API taken when its name is added, and it is kept until the name is removed, so stages can move between releases without redeploying. `GET /hello` returns `message`, which stands in for a change to the API.

```sh
terraform init

# v1 on both stages
terraform apply

# Change the API and release it to dev only
terraform apply -var='message=v2' -var='releases=["v1","v2"]' -var='stage_releases={dev="v2",prod="v1"}'

# Promote v2 to prod: nothing is redeployed
terraform apply -var='message=v2' -var='releases=["v1","v2"]' -var='stage_releases={dev="v2",prod="v2"}'

# Roll prod back to v1: nothing is redeployed
terraform apply -var='message=v2' -var='releases=["v1","v2"]' -var='stage_releases={dev="v2",prod="v1"}'
```

Check each step with `curl "$(terraform output -json invoke_urls | jq -r .prod)/hello"`. Allow up to about 30 seconds for a stage to switch.

## Notes

- Add a release name in the same apply as the change it should contain. Changing the API without adding a name changes nothing the stages serve.
- A release also captures the resource policy, so rolling back rolls back the policy too. Stage settings, WAF, API keys and usage plans are not part of a release.
- `stage_releases` in this example feeds each stage's `release`. Every stage must name a release that is in `releases`; the plan fails otherwise.

Run `terraform destroy` when you are done.
