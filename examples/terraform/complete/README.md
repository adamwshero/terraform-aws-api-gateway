# Complete example

Two stages (`dev`, `prod`) of a dual-stack (IPv4 and IPv6) REGIONAL REST API, each with its own settings:

- stage variables, X-Ray, metrics; on `prod` also throttling, a per-method limit on `GET /orders` and a WAF web ACL with a rate-limit rule
- a usage plan with an API key, required by `GET /orders`, with a tighter limit on `prod`'s `GET /orders`
- a model, a resource policy and response compression
- redeploys only when the API changes
- off by default: logging, a custom domain with a routing rule, and a canary on `prod`

The API in [openapi.yaml](openapi.yaml) uses mock integrations, so it works without a backend.

```sh
terraform init
terraform apply
curl "$(terraform output -json invoke_urls | jq -r .dev)/hello"
curl -H "x-api-key: $(terraform output -raw api_key)" "$(terraform output -json invoke_urls | jq -r .prod)/orders"
```

## Custom domain

```sh
terraform apply \
  -var='domain_name=api.example.com' \
  -var='certificate_arn=arn:aws:acm:us-east-1:111111111111:certificate/...'
```

`prod` is mapped at the root of the domain and `dev` at `/dev`. A routing rule sends requests that carry the header `x-environment: dev` to `dev` as well. Point DNS (A and AAAA alias records) at the target in `terraform output custom_domain_target`. API Gateway reserves `/ping` and `/sping` at the root of custom domains for its own health checks, so avoid those paths.

## Logging

```sh
terraform apply -var='enable_logging=true'
```

This turns on access logs, execution logs (`INFO` on `dev`, `ERROR` on `prod`), and also delivers `prod`'s execution logs to a log group of your own (events up to 1 MB; API Gateway keeps writing them to its own log group too). Logging needs the region's API Gateway logging role, an account setting shared by every API in the region. If the region has none, add `-var='manage_account_settings=true'`: the module then sets it to `cloudwatch_role_arn`, or to a role this example creates.

## Notes

- `-var='enable_canary=true'` sends 10% of `prod`'s requests to its canary, which sees `environment = prod-canary`.
- Costs: the WAF web ACL and its rule are billed monthly (prorated hourly), plus per-request charges. No stage has a cache cluster.

Run `terraform destroy` when you are done.
