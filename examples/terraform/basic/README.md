# Basic example

A REGIONAL REST API with one stage (`dev`) and no custom domain. The API is defined in [openapi.yaml](openapi.yaml) and uses a mock integration, so it works without a backend.

```sh
terraform init
terraform apply
curl "$(terraform output -raw invoke_url)/hello"
```

Run `terraform destroy` when you are done.

## Notes

- This is the "no custom domain" mode: callers use the default `execute-api` URL. See [complete](../complete) for custom domains, WAF, logging, usage plans and API keys.
- It does not turn on logging, so it needs no logging role and leaves the region's API Gateway account settings alone.
