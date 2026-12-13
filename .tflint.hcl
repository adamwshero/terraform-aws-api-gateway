# tflint configuration (https://github.com/terraform-linters/tflint). CI runs `tflint` with this file.
plugin "terraform" {
  enabled = true
  preset  = "all"
}
