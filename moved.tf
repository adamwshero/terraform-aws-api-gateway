# State changes for upgrades from 1.x. These run on their own; see UPGRADE-2.0.md for the moves a caller
# makes (stage-keyed resources), which a module cannot know in advance.

# The access log group is created only when access_log_format is set.
moved {
  from = aws_cloudwatch_log_group.this
  to   = aws_cloudwatch_log_group.this[0]
}

# One resource policy per API instead of one copy per stage. Destroying a copy deleted the API's only policy,
# so the extra copies are forgotten, not destroyed.
moved {
  from = aws_api_gateway_rest_api_policy.this[0]
  to   = aws_api_gateway_rest_api_policy.api[0]
}

removed {
  from = aws_api_gateway_rest_api_policy.this

  lifecycle {
    destroy = false
  }
}

# The region's API Gateway account setting is managed only with manage_account_settings = true. Forget the
# 1.x copy instead of destroying it: with AWS provider 6.x, destroying it resets the region's CloudWatch role.
removed {
  from = aws_api_gateway_account.this

  lifecycle {
    destroy = false
  }
}
