# Private example

A PRIVATE REST API that only accepts requests arriving through one interface VPC endpoint for `execute-api`. The resource policy allows `execute-api:Invoke` only when `aws:SourceVpce` is that endpoint.

You need an interface VPC endpoint for `com.amazonaws.<region>.execute-api` in the VPC that will call the API:

```sh
terraform init
terraform apply -var='vpc_endpoint_id=vpce-0123456789abcdef0'
```

From inside the VPC, with private DNS enabled on the endpoint, call `GET <invoke_url>/hello`. Requests from anywhere else are refused.

## Notes

- A PRIVATE API cannot be deployed until it has a resource policy. The module creates the policy before the deployment (before 1.5.0 the first apply could fail with "Private REST API doesn't have a resource policy attached to it").
- `put_rest_api_mode = "merge"` keeps settings that are not in the OpenAPI definition, such as VPC endpoint associations made outside Terraform.
- The module manages the region's API Gateway account settings. Applying this example sets the region's CloudWatch logging role to `cloudwatch_role_arn`, or to a role it creates, replacing any role already set there.

Run `terraform destroy` when you are done.
