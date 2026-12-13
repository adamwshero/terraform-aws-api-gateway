# AgentCore example

A REGIONAL REST API whose `prod` stage AI agents can call as MCP tools, through an Amazon Bedrock AgentCore gateway:

- The gateway, created here, accepts MCP requests signed with AWS credentials (SigV4).
- The module adds the `prod` stage to the gateway as a target. AgentCore reads the stage's OpenAPI export and offers the operations selected by `tool_filters` as tools, named `<target>___<operationId>` (`listOrders`, `createOrder`, and `getOrder`, renamed `get_order`). The descriptions come from `tool_overrides`.
- The API's methods use IAM authorization. The gateway signs its calls with its role, which may invoke only this API's `prod` stage.

The API in [openapi.yaml](openapi.yaml) uses mock integrations, so it works without a backend.

```sh
terraform init
terraform apply
terraform output gateway_url
```

AgentCore must be available in the region (`region` defaults to `us-east-1`). Connect an MCP client that signs requests with SigV4 for the `bedrock-agentcore` service to `gateway_url`, and call `tools/list` to see the tools.

## Notes

- The API must be `REGIONAL` or `EDGE` (not `PRIVATE`), in the same account and region as the gateway, with its default `execute-api` endpoint on. The module checks this before planning.
- Only the operations in `tool_filters` become tools. Leave out anything an agent should not call.
- AgentCore reads the stage only when the target is created or updated. The module updates the target whenever the stage serves a new deployment, so the tools follow the API.
- `outbound_auth = "API_KEY"` sends an API key in the `x-api-key` header instead of signing: create an `aws_bedrockagentcore_api_key_credential_provider` with the key and pass its ARN as `api_key.provider_arn`. The methods then require an API key (an `api_key` security scheme) instead of IAM authorization, and the key must be in a usage plan for the stage.

Run `terraform destroy` when you are done.
