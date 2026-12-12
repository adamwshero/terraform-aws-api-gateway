# tflint configuration (https://github.com/terraform-linters/tflint). CI runs `tflint` with this file.
plugin "terraform" {
  enabled = true
  preset  = "all"
}

# 17 input variables are declared but never used. Removing them would break callers that still
# set them, so they stay until 2.0.0. CI reports them in a separate step that does not fail.
rule "terraform_unused_declarations" {
  enabled = false
}
