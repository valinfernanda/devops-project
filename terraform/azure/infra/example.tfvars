# Example inputs for the infra layer. Copy, edit, and pass with -var-file:
#   cp example.tfvars my.tfvars          # my.tfvars is git-ignored (*.tfvars)
#   terraform plan -var-file=my.tfvars
# Only budget_emails is required; everything else has a default in variables.tf.

budget_emails = ["you@example.com"]

# suffix        = "vf8a2"          # name taken? change it here AND in bootstrap, then: grep -rn vf8a2 helm gitops (Step 8.3)
# node_vm_size  = "Standard_B2s"   # if the region has no capacity for it: Standard_B2als_v2, Standard_D2als_v6
# node_count    = 2
# budget_amount = 150
