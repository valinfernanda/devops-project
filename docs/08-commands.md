# Phase 8 commands: Azure (cheat sheet)

Short version of [08-azure.md](08-azure.md): only the commands, in sprint order. Run everything **inside Ubuntu
(WSL)**, in the **project root**. 🔮 = written before the first real run (no Azure account yet).

> 🔑 Three Terraform layers, always in this order: **bootstrap → infra → platform** to build, **platform → infra →
> bootstrap** to destroy. Argo CD installs everything inside the cluster from `gitops/aks/apps`.

## ✅ Before the account exists (any day, $0)

```bash
bash scripts/ci-local.sh terraform     # fmt, validate (incl. the 3 Azure layers), tflint, Trivy
bash scripts/ci-local.sh helm          # lint + kubeconform incl. dev+aks-dev, prod+aks-prod, gitops/aks
```

## 👤 Sign-up day (Step 8.3)

```bash
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash           # Azure CLI
az login --use-device-code
az account show -o table
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
echo 'export ARM_SUBSCRIPTION_ID='"$ARM_SUBSCRIPTION_ID" >> ~/.bashrc

for ns in Microsoft.ContainerService Microsoft.ContainerRegistry Microsoft.KeyVault Microsoft.DBforPostgreSQL \
          Microsoft.Network Microsoft.Storage Microsoft.ManagedIdentity Microsoft.Compute Microsoft.Consumption; do
  az provider register --namespace "$ns"; done

az vm list-usage --location westeurope -o table | grep -Ei 'Total Regional vCPUs|Standard BS Family'   # need 4 (6 during upgrades)
az storage account check-name --name stdevopslabtfvf8a2 -o table
az acr check-name --name acrdevopslabvf8a2 -o table
```

## 🏗️ Build (Steps 8.3–8.5)

```bash
# layer 0: state storage (local state)
terraform -chdir=terraform/azure/bootstrap init
terraform -chdir=terraform/azure/bootstrap plan -out=tfplan && terraform -chdir=terraform/azure/bootstrap apply tfplan
terraform -chdir=terraform/azure/bootstrap output -raw backend_config > terraform/azure/backend.hcl

# layer 1: Azure resources
cp terraform/azure/infra/example.tfvars terraform/azure/infra/my.tfvars    # put YOUR e-mail in my.tfvars (git-ignored)
terraform -chdir=terraform/azure/infra init -backend-config=../backend.hcl
terraform -chdir=terraform/azure/infra plan -var-file=my.tfvars -out=tfplan && terraform -chdir=terraform/azure/infra apply tfplan
terraform -chdir=terraform/azure/infra output

# one-time: the images dev/prod run today → ACR
for f in dev prod; do tag=$(awk '/^  tag:/{print $2; exit}' helm/taskapi/values-$f.yaml)
  az acr import --name acrdevopslabvf8a2 --source ghcr.io/valinfernanda/taskapi:$tag --image taskapi:$tag --force; done

# layer 2: platform module on AKS (Envoy Gateway, Argo CD, root app, ESO service account)
terraform -chdir=terraform/azure/platform init -backend-config=../backend.hcl
terraform -chdir=terraform/azure/platform plan -out=tfplan && terraform -chdir=terraform/azure/platform apply tfplan
az aks get-credentials -g rg-devopslab -n aks-devopslab --admin
kubectl config use-context aks-devopslab-admin
```

## 🔎 Look around

```bash
kubectl config current-context                     # ⚠️ kind-devops-lab or aks-devopslab-admin? check before changing anything
kubectl get nodes -o wide
kubectl -n argocd get applications                 # all Synced / Healthy
kubectl -n envoy-gateway-system get svc            # EXTERNAL-IP = the static IP
kubectl -n taskapi-prod get externalsecret,secret,pods
curl -s http://taskapi-vf8a2.westeurope.cloudapp.azure.com/health
```

## 🖥️ The UIs (port-forward only, nothing public except prod)

| UI | Command | URL |
|---|---|---|
| Argo CD | `kubectl -n argocd port-forward svc/argocd-server 8080:80` | <http://localhost:8080> (admin) |
| Grafana | `kubectl -n monitoring port-forward svc/kps-grafana 3000:80` | <http://localhost:3000> (admin) |
| Prometheus | `kubectl -n monitoring port-forward svc/kps-kube-prometheus-stack-prometheus 9090` | <http://localhost:9090> |
| taskapi dev | `kubectl -n taskapi-dev port-forward svc/taskapi 8000:80` | <http://localhost:8000/health> |

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d; echo
```

## 👤 GitHub: switch on `acr-import` (Step 8.7)

```bash
terraform -chdir=terraform/azure/infra output github_ci
# GitHub → Settings → Secrets and variables → Actions → Variables → New repository variable (×4):
#   AZURE_CLIENT_ID  AZURE_TENANT_ID  AZURE_SUBSCRIPTION_ID  ACR_NAME
az acr repository show-tags --name acrdevopslabvf8a2 --repository taskapi -o table   # after a merge: new tag here
```

## 💶 Money (Step 8.8)

```bash
az consumption usage list --start-date $(date +%Y-%m-01) --end-date $(date +%F) \
  --query "[].{item:instanceName, cost:pretaxCost}" -o table | sort -k2 -n | tail
# pause                                                  # resume
az aks stop -g rg-devopslab -n aks-devopslab             # az postgres flexible-server start -g rg-devopslab -n psql-devopslab-vf8a2
az postgres flexible-server stop -g rg-devopslab -n psql-devopslab-vf8a2   # az aks start -g rg-devopslab -n aks-devopslab
```
⚠️ A stopped database starts again by itself after 7 days.

## 🧹 Destroy (before day 30)

```bash
terraform -chdir=terraform/azure/platform destroy
terraform -chdir=terraform/azure/infra destroy -var-file=my.tfvars
terraform -chdir=terraform/azure/bootstrap destroy
az group list -o table                              # nothing "devopslab" left
kubectl config delete-context aks-devopslab-admin
# + delete the GitHub variable ACR_NAME
```

## ⛔ Don't

```bash
kubectl delete …                         # without checking `kubectl config current-context` first
git add terraform/azure/infra/my.tfvars  # your e-mail (it's git-ignored; don't force it)
az aks get-credentials … && kubectl apply -f …   # Argo CD owns what runs; change Git instead
terraform -chdir=terraform/azure/bootstrap destroy   # before the other two: their state lives there
```
