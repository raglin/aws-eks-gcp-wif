# EKS Workload Identity Federation Demo

Demonstrates cross-cloud workload identity federation from Amazon EKS to Google Cloud Platform. An EKS pod (cert-manager) uses AWS Pod Identity to obtain a token, exchanges it via GCP Workload Identity Federation for a GCP access token, and uses that to solve DNS-01 challenges against Google Cloud DNS — issuing a real Let's Encrypt certificate without any long-lived GCP credentials.

```
EKS Pod (cert-manager)
      │
      ├─ Pod Identity token injected by EKS
      │
      ▼
GCP Workload Identity Federation
      │  (exchanges AWS token → GCP access token)
      ▼
Google Cloud DNS (DNS-01 challenge solver)
      │
      ▼
Let's Encrypt issues cert → stored in Kubernetes secret ✅
```

## Prerequisites

- AWS CLI configured with appropriate permissions
- Google Cloud CLI (`gcloud`) authenticated (`gcloud auth login`)
- Terraform
- kubectl
- Helm
- A GCP project with billing enabled
- A domain with DNS hosted (or managed) in Google Cloud DNS

## What Terraform Creates

**AWS:**
- VPC with public/private subnets
- EKS cluster (Auto Mode)
- IAM role for cert-manager with Pod Identity association

**GCP:**
- Enables required APIs (IAM, IAM Credentials, Cloud DNS)
- Service account (`cert-manager-dns`) with `roles/dns.admin`
- Workload Identity Federation pool + OIDC provider (linked to EKS cluster OIDC issuer)
- IAM binding allowing the EKS cert-manager service account to impersonate the GCP service account
- Outputs a GCP credential config JSON for the WIF token exchange

## Getting Started

### 1. Deploy Infrastructure

```bash
terraform init
terraform apply
```

### 2. Configure kubectl

```bash
aws eks update-kubeconfig --region $(terraform output -raw region) --name $(terraform output -raw cluster_name)
```

### 3. Create the GCP Credentials Secret

This creates a Kubernetes secret containing the WIF credential config that tells cert-manager how to exchange its Pod Identity token for a GCP access token.

```bash
kubectl create namespace cert-manager

terraform output -raw gcp_credential_config | kubectl create secret generic gcp-credentials \
  -n cert-manager --from-file=config.json=/dev/stdin
```

### 4. Install cert-manager

```bash
helm repo add jetstack https://charts.jetstack.io && helm repo update

helm install cert-manager jetstack/cert-manager \
  --namespace cert-manager \
  --values config/cert-manager.yaml
```

The [config/cert-manager.yaml](config/cert-manager.yaml) values file mounts the GCP credentials secret and sets the `GOOGLE_APPLICATION_CREDENTIALS` environment variable so cert-manager can authenticate to GCP.

### 5. Create the Issuer and Certificate

Generate `issuer-and-cert.yaml` from the template:

```bash
export GCP_PROJECT_ID=<your-gcp-project-id>
export ACME_EMAIL=<your-email>
export DOMAIN=<your-domain>

envsubst < issuer-and-cert.yaml.tpl > issuer-and-cert.yaml
kubectl apply -f issuer-and-cert.yaml
```

### 6. Monitor

```bash
# Watch certificate status
kubectl get certificate demo-cert -n default -w

# Watch ACME challenges
kubectl get challenges -A -w

# cert-manager logs
kubectl logs -n cert-manager -l app.kubernetes.io/name=cert-manager -f
```

Once `READY=True`, inspect the issued certificate:

```bash
kubectl get secret demo-cert-tls -n default \
  -o jsonpath='{.data.tls\.crt}' \
  | base64 -d \
  | openssl x509 -text -noout \
  | grep -E "Issuer|Subject|DNS|Validity" -A 2
```

## Cleanup

### Kubernetes Resources

```bash
kubectl delete -f issuer-and-cert.yaml
kubectl delete secret demo-cert-tls -n default
helm uninstall cert-manager -n cert-manager
kubectl delete secret gcp-credentials -n cert-manager
kubectl delete namespace cert-manager
```

### Infrastructure

```bash
terraform destroy
```

This destroys all AWS and GCP resources. GCP soft-deletes WIF pools/providers for 30 days, but the Terraform module uses random suffixes on resource names so re-creating will never conflict with previously deleted resources.
