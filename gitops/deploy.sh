#!/bin/bash
set -e

# Check if logged in to OpenShift
if ! oc whoami &> /dev/null; then
    echo "Not logged in to OpenShift. Exiting..."
    exit 1
fi

echo "=== Bootstrapping OpenShift GitOps (ArgoCD) ==="

# Create namespace and subscription (errors ignored — may already exist)
oc create namespace openshift-gitops 2>/dev/null || echo "Namespace openshift-gitops already exists"
oc create -k cluster-config/openshift-gitops 2>/dev/null || true

# Wait for the GitOps operator to install ArgoCD CRDs
# This replaces the fixed 'sleep 30s' which was not long enough
echo "Waiting for ArgoCD CRDs to be installed by the operator..."
MAX_WAIT=300  # 5 minutes
ELAPSED=0
INTERVAL=10
until oc get crd argocds.argoproj.io &>/dev/null; do
    if [ $ELAPSED -ge $MAX_WAIT ]; then
        echo "ERROR: Timed out after ${MAX_WAIT}s waiting for ArgoCD CRDs."
        echo "Check the openshift-gitops-operator subscription:"
        echo "  oc get subscription openshift-gitops-operator -n openshift-gitops"
        echo "  oc get installplan -n openshift-gitops"
        exit 1
    fi
    echo "  ArgoCD CRD not ready yet (${ELAPSED}s elapsed)... retrying in ${INTERVAL}s"
    sleep $INTERVAL
    ELAPSED=$((ELAPSED + INTERVAL))
done
echo "✓ ArgoCD CRDs available after ${ELAPSED}s"

# Wait for the ArgoCD server pod to be running before applying the instance
echo "Applying ArgoCD instance and GitOps configuration..."
oc apply -k cluster-config/openshift-gitops

echo ""
echo "=== Waiting for ArgoCD server to become available ==="
until oc rollout status deployment/openshift-gitops-server -n openshift-gitops --timeout=5s &>/dev/null; do
    echo "  ArgoCD server not ready yet..."
    sleep 10
done
echo "✓ ArgoCD server is running"

echo ""
echo "=== OpenShift GitOps deployed successfully ==="
ARGOCD_ROUTE=$(oc get route openshift-gitops-server -n openshift-gitops -o jsonpath='{.spec.host}' 2>/dev/null || echo "route not yet available")
echo "  ArgoCD UI: https://${ARGOCD_ROUTE}"
echo ""
echo "Next: apply your GitOps Application profile, e.g.:"
echo "  oc apply -f apps/kvm-ocp-virt/cluster-config.yaml"
