# =============================================================================
# LAYER 1: the cluster. The same 3-node kind cluster as Phase 3
# (k8s/kind-cluster.yaml), written as Terraform code instead of a kind YAML file.
#
#   terraform -chdir=terraform/local/cluster init
#   terraform -chdir=terraform/local/cluster plan -out=tfplan
#   terraform -chdir=terraform/local/cluster apply tfplan
#
# Explained in docs/04-terraform.md, Steps 4.3 to 4.5.
#
# ⚠️ kind cannot change a running cluster: ANY change below (one more worker, another
# port) makes `terraform plan` say "must be replaced" = delete + create, and everything
# inside the cluster is lost. That's fine for a lab cluster (cattle, not pets); the
# platform layer (../platform) re-installs everything on top with one apply.
# =============================================================================

provider "kind" {}

resource "kind_cluster" "this" {
  name = var.cluster_name

  # Wait until the control plane answers before Terraform calls the cluster "created",
  # so the next layer can connect immediately.
  wait_for_ready = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    # The "brain": API server, scheduler, controller-manager, etcd.
    node {
      role  = "control-plane"
      image = var.node_image

      # The door from the laptop into the cluster (same as Phase 3):
      #   laptop 127.0.0.1:8090 → this node's port 30080 → Envoy Gateway (NodePort)
      extra_port_mappings {
        container_port = var.gateway_node_port
        host_port      = var.gateway_host_port
        listen_address = "127.0.0.1" # only from this laptop, not from your Wi-Fi network
        protocol       = "TCP"
      }
    }

    # Workers run the application pods. A "dynamic block" writes one node { } block
    # per item: here worker_count identical blocks, instead of copy-pasting them.
    dynamic "node" {
      for_each = range(var.worker_count)
      content {
        role  = "worker"
        image = var.node_image
      }
    }
  }
}
