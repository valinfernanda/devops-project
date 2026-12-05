# =============================================================================
# Inputs of the k8s-platform module. Every cluster-specific choice is a variable,
# so the same module runs on kind (laptop) and on AKS (Phase 8):
#
#   setting                        kind (now)        AKS (Phase 8)
#   gateway_service_type           NodePort          LoadBalancer (public IP)
#   gateway_node_port              30080             null (cloud picks)
#   metrics_server_insecure_tls    true              false (AKS ships its own)
#   gateway_service_annotations    {}                which static public IP to use
# =============================================================================

# --- Add-on versions (pinned; bump them on purpose, in a PR) -----------------

variable "envoy_gateway_version" {
  description = "Envoy Gateway Helm chart version (oci://docker.io/envoyproxy/gateway-helm)."
  type        = string
  default     = "v1.10.0"
}

variable "install_metrics_server" {
  description = "Install metrics-server (kubectl top + HPA). false on clusters that already have one (AKS)."
  type        = bool
  default     = true
}

variable "metrics_server_chart_version" {
  description = "metrics-server Helm chart version (https://kubernetes-sigs.github.io/metrics-server/)."
  type        = string
  default     = "3.14.0"
}

variable "metrics_server_insecure_tls" {
  description = "Skip kubelet certificate checks. Needed on kind (self-signed kubelet certs). NEVER on a real cluster."
  type        = bool
  default     = false # safe default: the caller must opt in
}

# --- The front door ------------------------------------------------------------

variable "gateway_name" {
  description = "Name of the shared Gateway that app HTTPRoutes attach to (parentRefs)."
  type        = string
  default     = "main"
}

variable "gateway_service_type" {
  description = "Kubernetes Service type of the Envoy proxy: NodePort (kind) or LoadBalancer (cloud)."
  type        = string
  default     = "LoadBalancer"

  validation {
    condition     = contains(["NodePort", "LoadBalancer"], var.gateway_service_type)
    error_message = "gateway_service_type must be NodePort or LoadBalancer."
  }
}

variable "gateway_node_port" {
  description = "Fixed NodePort for HTTP (only when gateway_service_type = NodePort). null = Kubernetes picks one."
  type        = number
  default     = null

  validation {
    condition     = var.gateway_node_port == null ? true : (var.gateway_node_port >= 30000 && var.gateway_node_port <= 32767)
    error_message = "gateway_node_port must be null or in the NodePort range 30000-32767."
  }
}

variable "gateway_service_annotations" {
  description = "Annotations on the Envoy proxy's Service. On AKS they pick the static public IP (azure-pip-name) and its resource group."
  type        = map(string)
  default     = {}
}

# --- Namespaces for the apps ---------------------------------------------------

variable "app_namespaces" {
  description = "Namespaces created for app teams: Pod Security 'restricted' + allowed to attach routes to the Gateway."
  type        = set(string)
  default     = []
}

variable "pod_security_level" {
  description = "Pod Security Standard enforced in app namespaces (privileged, baseline, restricted)."
  type        = string
  default     = "restricted"

  validation {
    condition     = contains(["privileged", "baseline", "restricted"], var.pod_security_level)
    error_message = "pod_security_level must be privileged, baseline or restricted."
  }
}

# --- Argo CD (Phase 6) ----------------------------------------------------------

variable "install_argocd" {
  description = "Install Argo CD (GitOps) and the root Application that points it at the Git repo."
  type        = bool
  default     = false # opt in: a cluster can be managed without GitOps
}

variable "argocd_chart_version" {
  description = "argo-cd Helm chart version (https://argoproj.github.io/argo-helm). Chart 10.20.4 = Argo CD v3.6.4."
  type        = string
  default     = "10.20.4"
}

variable "argocd_apps_chart_version" {
  description = "argocd-apps Helm chart version: creates the root Application."
  type        = string
  default     = "2.0.10"
}

variable "argocd_hostname" {
  description = "Hostname of the Argo CD UI on the shared Gateway (e.g. argocd.localhost). null = no HTTPRoute (use kubectl port-forward)."
  type        = string
  default     = null
}

variable "gitops_repo_url" {
  description = "Git repository Argo CD watches (HTTPS clone URL). A public repo needs no credentials."
  type        = string
  default     = ""

  validation {
    condition     = !var.install_argocd || startswith(var.gitops_repo_url, "https://")
    error_message = "gitops_repo_url must be an https:// URL when install_argocd is true."
  }
}

variable "gitops_revision" {
  description = "Branch, tag or commit the root Application follows. Normally the protected main branch."
  type        = string
  default     = "main"
}

variable "gitops_apps_path" {
  description = "Folder in the repo with the Application/AppProject files (the 'apps' of app-of-apps)."
  type        = string
  default     = "gitops/apps"
}

# --- Monitoring (Phase 7) -------------------------------------------------------

variable "monitoring_namespace" {
  description = "Namespace for Prometheus/Grafana/Loki (installed by Argo CD from Git). Terraform creates it + the Grafana admin Secret. null = skip."
  type        = string
  default     = null
}
