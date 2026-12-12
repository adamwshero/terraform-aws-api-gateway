# Basic example

A REGIONAL REST API with one stage (`dev`), access logging and no custom domain. The API is defined in [openapi.yaml](openapi.yaml) and uses a mock integration, so it works without a backend.

```sh
terraform init
terraform apply
curl "$(terraform output -raw invoke_url)/hello"
```

Run `terraform destroy` when you are done.

## Notes

- The module manages the region's API Gateway account settings. Applying this example sets the region's CloudWatch logging role to `cloudwatch_role_arn`, or to a role it creates, replacing any role already set there. If your region already has one, pass it as `cloudwatch_role_arn`.
- `cache_cluster_enabled = false` because the module turns on a cache cluster (billed hourly) by default.
- This is the "no custom domain" mode: callers use the default `execute-api` URL. See [complete](../complete) for custom domains, WAF, usage plans and API keys.
