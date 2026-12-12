# Complete example

Two stages (`dev`, `prod`) of a REGIONAL REST API with:

- per-stage method settings (metrics, logging, throttling on `prod`)
- a usage plan with an API key, required by `GET /orders`
- a model, a resource policy, X-Ray tracing and access logging
- a WAF web ACL with a rate-limit rule on both stages
- redeploys only when the API changes (`redeploy_on_every_apply = false`)
- optional custom domains and canary, off by default

The API in [openapi.yaml](openapi.yaml) uses mock integrations, so it works without a backend.

```sh
terraform init
terraform apply
curl "$(terraform output -json invoke_urls | jq -r .dev)/hello"
```

`GET /orders` needs the API key in an `x-api-key` header. Find its value in the API Gateway console under API keys, or with `aws apigateway get-api-keys --include-values`.

## Custom domains

Pass one domain name per stage, in stage order, and an ACM certificate in the same region that covers all of them:

```sh
terraform apply \
  -var='domain_names=["api-dev.example.com","api.example.com"]' \
  -var='certificate_arn=arn:aws:acm:us-east-1:111111111111:certificate/...'
```

Each domain is mapped at its root. Point DNS at the `regional_domain_name` and `regional_zone_id` in `terraform output -json custom_domains`. API Gateway reserves `/ping` and `/sping` at the root of custom domains for its own health checks, so avoid those paths.

## Notes

- The module manages the region's API Gateway account settings. Applying this example sets the region's CloudWatch logging role to `cloudwatch_role_arn`, or to a role it creates, replacing any role already set there. If your region already has one, pass it as `cloudwatch_role_arn`.
- The first apply creates method settings that need one more `terraform apply` to settle: the AWS provider does not send `false` values when it creates them. After that, plans with no changes are clean.
- Costs: the WAF web ACL and its rule are billed monthly (prorated hourly), plus per-request charges. `cache_cluster_enabled = false` avoids the cache cluster the module turns on by default.

Run `terraform destroy` when you are done.
