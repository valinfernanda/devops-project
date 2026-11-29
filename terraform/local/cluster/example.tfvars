# Example overrides for the cluster layer. Copy, edit, and pass with -var-file:
#   cp example.tfvars my.tfvars          # my.tfvars is git-ignored (*.tfvars)
#   terraform plan -var-file=my.tfvars
# Everything here is optional: the defaults in variables.tf rebuild the Phase 3 cluster.

# cluster_name      = "devops-lab"
# worker_count      = 2
# gateway_host_port = 8090     # change if another program uses 8090 on your laptop
