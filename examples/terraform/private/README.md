# Private example

A PRIVATE REST API that only accepts requests arriving through one interface VPC endpoint for `execute-api`. The resource policy allows `execute-api:Invoke` only when `aws:SourceVpce` is that endpoint.

You need an interface VPC endpoint for `com.amazonaws.<region>.execute-api` in the VPC that will call the API:

```sh
terraform init
terraform apply -var='vpc_endpoint_id=vpce-0123456789abcdef0'
```

From inside the VPC, with private DNS enabled on the endpoint, call `GET <invoke_url>/hello`. Requests from anywhere else are refused.

## Private custom domain (optional)

```sh
terraform apply \
  -var='vpc_endpoint_id=vpce-0123456789abcdef0' \
  -var='private_domain_name=api.internal.example.com' \
  -var='certificate_arn=arn:aws:acm:us-east-1:111111111111:certificate/...'
```

The domain gets its own policy (the same VPC endpoint condition) and an access association with the VPC endpoint, and the stage is mapped at its root. Point a private DNS record for the name at the VPC endpoint.

## Notes

- A PRIVATE API cannot be deployed until it has a resource policy. The module creates the policy before the deployment.
- `put_rest_api_mode = "merge"` keeps settings that are not in the OpenAPI definition, such as VPC endpoint associations made outside Terraform.

Run `terraform destroy` when you are done.
