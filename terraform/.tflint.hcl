# =============================================================================
# TFLint: a linter for Terraform. `terraform validate` checks that the code is
# CORRECT; TFLint checks that it is GOOD: unused variables, missing descriptions or
# types, providers without version constraints, deprecated syntax...
#
#   docker run --rm -v "$PWD:/data" -w /data ghcr.io/terraform-linters/tflint:v0.66.0 \
#     --chdir=terraform --recursive --config="$PWD/terraform/.tflint.hcl"
# (scripts/ci-local.sh and the CI "terraform" job run exactly this)
# =============================================================================

config {
  # Also lint the code of modules we call (../../modules/k8s-platform),
  # with the values the caller passes in.
  call_module_type = "local"
}

# The "terraform" ruleset is BUNDLED with TFLint: no download, no `tflint --init`.
# "recommended" = HashiCorp's own style guide rules.
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# A few rules from the "all" preset that are worth having on top:
rule "terraform_documented_variables" { enabled = true } # every variable has a description
rule "terraform_documented_outputs" { enabled = true }   # every output has a description
rule "terraform_typed_variables" { enabled = true }      # every variable has a type
rule "terraform_naming_convention" { enabled = true }    # snake_case names
rule "terraform_standard_module_structure" { enabled = true } # main.tf / variables.tf / outputs.tf
