output "api_gateway_rest_api_arn" {
  description = "Arn of the REST API."
  value       = aws_api_gateway_rest_api.this.arn
}

output "api_gateway_rest_api_name" {
  description = "Name of the REST API."
  value       = aws_api_gateway_rest_api.this.name
}

output "api_gateway_rest_api_id" {
  description = "Id of the REST API."
  value       = aws_api_gateway_rest_api.this.id
}

output "api_gateway_rest_api_execution_arn" {
  description = "Execution Arn of the REST API."
  value       = aws_api_gateway_rest_api.this.execution_arn
}

output "api_gateway_rest_api_root_resource_id" {
  description = "Id of the REST API's root resource (\"/\")."
  value       = aws_api_gateway_rest_api.this.root_resource_id
}

output "stages" {
  description = "The stages, keyed by stage name: arn, id, invoke_url, execution_arn, web_acl_arn and deployment_id."
  value = {
    for name, stage in aws_api_gateway_stage.this : name => {
      arn           = stage.arn
      id            = stage.id
      invoke_url    = stage.invoke_url
      execution_arn = stage.execution_arn
      web_acl_arn   = stage.web_acl_arn
      deployment_id = stage.deployment_id
    }
  }
}

output "deployment_id" {
  description = "Id of the deployment every stage serves, or null with releases (see release_deployment_ids)."
  value       = try(aws_api_gateway_deployment.this[0].id, null)
}

output "release_deployment_ids" {
  description = "Deployment id of each release, keyed by release name."
  value       = { for name, release in aws_api_gateway_deployment.release : name => release.id }
}

output "domain_names" {
  description = "The custom domain names, keyed by domain name, with the targets for DNS alias records: regional_domain_name and regional_zone_id (REGIONAL) or cloudfront_domain_name and cloudfront_zone_id (EDGE)."
  value = {
    for name, domain in aws_api_gateway_domain_name.this : name => {
      arn                    = domain.arn
      domain_name_id         = domain.domain_name_id
      regional_domain_name   = domain.regional_domain_name
      regional_zone_id       = domain.regional_zone_id
      cloudfront_domain_name = domain.cloudfront_domain_name
      cloudfront_zone_id     = domain.cloudfront_zone_id
    }
  }
}

output "usage_plan_ids" {
  description = "Id of each usage plan, keyed by name."
  value       = { for name, plan in aws_api_gateway_usage_plan.this : name => plan.id }
}

output "api_key_ids" {
  description = "Id of each API key, keyed by name."
  value       = { for name, key in aws_api_gateway_api_key.this : name => key.id }
}

output "api_key_values" {
  description = "Value of each API key, keyed by name."
  value       = { for name, key in aws_api_gateway_api_key.this : name => key.value }
  sensitive   = true
}

output "access_log_group_arn" {
  description = "Arn of the access log group, or null without access_log_format."
  value       = try(aws_cloudwatch_log_group.this[0].arn, null)
}

output "mcp_target_ids" {
  description = "AgentCore gateway target id of each stage with an mcp_target, keyed by stage name."
  value       = { for name, target in aws_bedrockagentcore_gateway_target.this : name => target.target_id }
}
