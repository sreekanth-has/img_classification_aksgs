#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# setup-azure.sh — Provision all Azure resources for the project
#
# Prerequisites:
#   1. Azure CLI installed:  https://learn.microsoft.com/en-us/cli/azure/install-azure-cli
#   2. Logged in:            az login
#   3. Subscription set:     az account set --subscription <YOUR_SUBSCRIPTION_ID>
#
# Usage:  chmod +x setup-azure.sh && ./setup-azure.sh
# ---------------------------------------------------------------------------

set -euo pipefail

# ======================== CONFIGURATION ========================
RESOURCE_GROUP="rg-imgclassify-dev"
LOCATION="eastus"                         # Pick a region with A100 quota

ACR_NAME="acrimgclassifygs"                 # Must be globally unique, lowercase
STORAGE_ACCOUNT="stimgclassifydevgs"        # Must be globally unique, lowercase
STORAGE_CONTAINER="images"

AKS_CLUSTER="aks-imgclassify-dev"
AKS_NODE_COUNT=1                          # System pool
GPU_POOL_NAME="gpupool"
GPU_VM_SIZE="Standard_NC24ads_A100_v4"    # Single A100 — check quota first
GPU_NODE_COUNT=1
# ===============================================================

echo "=== 1. Creating Resource Group ==="
az group create \
  --name "$RESOURCE_GROUP" \
  --location "$LOCATION"

echo "=== 2. Creating Azure Container Registry ==="
az acr create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$ACR_NAME" \
  --sku Basic \
  --admin-enabled true

echo "=== 3. Creating Storage Account ==="
az storage account create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$STORAGE_ACCOUNT" \
  --location "$LOCATION" \
  --sku Standard_LRS \
  --kind StorageV2

echo "=== 3a. Creating Blob Container ==="
STORAGE_KEY=$(az storage account keys list \
  --resource-group "$RESOURCE_GROUP" \
  --account-name "$STORAGE_ACCOUNT" \
  --query '[0].value' -o tsv)

az storage container create \
  --name "$STORAGE_CONTAINER" \
  --account-name "$STORAGE_ACCOUNT" \
  --account-key "$STORAGE_KEY"

echo "=== 4. Creating AKS Cluster (system pool only) ==="
az aks create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$AKS_CLUSTER" \
  --location "$LOCATION" \
  --node-count "$AKS_NODE_COUNT" \
  --node-vm-size Standard_DC2s_v3 \
  --generate-ssh-keys \
  --enable-managed-identity \
  --attach-acr "$ACR_NAME"

# echo "=== 5. Adding GPU Node Pool (A100) ==="
# az aks nodepool add \
#   --resource-group "$RESOURCE_GROUP" \
#   --cluster-name "$AKS_CLUSTER" \
#   --name "$GPU_POOL_NAME" \
#   --node-count "$GPU_NODE_COUNT" \
#   --node-vm-size "$GPU_VM_SIZE" \
#   --node-taints "sku=gpu:NoSchedule" \
#   --labels "gpu=true" \
#   --enable-cluster-autoscaler \
#   --min-count 0 \
#   --max-count 1

echo "=== 6. Getting AKS Credentials ==="
az aks get-credentials \
  --resource-group "$RESOURCE_GROUP" \
  --name "$AKS_CLUSTER" \
  --overwrite-existing

echo "=== 7. Verifying Cluster ==="
kubectl get nodes
echo ""
#kubectl get nodes -l agentpool="$GPU_POOL_NAME"

echo ""
echo "============================================"
echo "Setup complete! Summary:"
echo "  Resource Group  : $RESOURCE_GROUP"
echo "  ACR             : $ACR_NAME.azurecr.io"
echo "  Storage Account : $STORAGE_ACCOUNT"
echo "  AKS Cluster     : $AKS_CLUSTER"
echo "  GPU Pool        : $GPU_POOL_NAME ($GPU_VM_SIZE)"
echo "============================================"
echo ""
echo "Next steps:"
echo "  1. Create a Service Principal for GitHub Actions:"
echo "     az ad sp create-for-rbac --name sp-imgclassify \\"
echo "       --role contributor \\"
echo "       --scopes /subscriptions/<SUB_ID>/resourceGroups/$RESOURCE_GROUP \\"
echo "       --json-auth"
echo ""
echo "  2. Add these GitHub Secrets:"
echo "     AZURE_CREDENTIALS          = (JSON output from above)"
echo "     ACR_LOGIN_SERVER           = $ACR_NAME.azurecr.io"
echo "     ACR_USERNAME               = (from: az acr credential show --name $ACR_NAME)"
echo "     ACR_PASSWORD               = (from: az acr credential show --name $ACR_NAME)"
echo "     AZURE_STORAGE_CONNECTION_STRING = (from: az storage account show-connection-string --name $STORAGE_ACCOUNT)"
echo ""
echo "  3. Push to main branch to trigger the GitHub Actions pipeline."
