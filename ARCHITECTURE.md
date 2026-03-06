# Issuing Let's Encrypt Certificates using EKS Pod Identity and GCP Workload Identity Federation with Cloud DNS

## Introduction

This sample demonstrates how to use EKS Pod Identity and GCP Workload Identity Federation (WIF) to allow cert-manager running in an EKS cluster to solve DNS-01 challenges against Google Cloud DNS — issuing real Let's Encrypt certificates with no static credentials in the chain.

This doc shows how to:

- Deploy an EKS cluster and GCP WIF infrastructure using Terraform
- Configure EKS Pod Identity to inject short-lived AWS tokens into cert-manager pods
- Set up GCP Workload Identity Federation to accept and exchange those tokens for GCP credentials
- Deploy cert-manager to request Let's Encrypt certificates using DNS-01 validation via Google Cloud DNS
- Validate the full cross-cloud authentication and certificate issuance chain

## Overview of Solution

The solution uses keyless, short-lived credential exchange across clouds. No IAM keys or service account JSON files are stored anywhere — the authentication chain is fully dynamic.

| Component | Role |
|---|---|
| EKS Pod Identity Agent | Injects a short-lived AWS OIDC token into cert-manager pods at a well-known file path |
| GCP Workload Identity Federation | Accepts the AWS token and exchanges it for a short-lived GCP access token via GCP STS |
| GCP Service Account (`cert-manager-dns`) | The GCP identity that cert-manager impersonates; granted `roles/dns.admin` on Cloud DNS |
| Google Cloud DNS | Hosts the DNS zone where cert-manager creates TXT records for DNS-01 challenges |
| cert-manager | Requests certificates from Let's Encrypt and solves DNS-01 challenges via the Cloud DNS API |

The full token exchange flow:

```
cert-manager pod (EKS)
  │
  ├─ Pod Identity Agent injects AWS OIDC token
  │   └─ /var/run/secrets/pods.eks.amazonaws.com/serviceaccount/eks-pod-identity-token
  │
  └─ GCP auth library reads credential config (mounted from K8s secret)
      │
      ▼
  POST https://sts.googleapis.com/v1/token   (exchange AWS token → GCP token)
      │
      ▼
  Impersonate cert-manager-dns@<project>.iam.gserviceaccount.com
      │
      ▼
  Google Cloud DNS API → create TXT record for DNS-01 challenge
      │
      ▼
  Let's Encrypt verifies TXT record → issues certificate
      │
      ▼
  Certificate stored in Kubernetes secret ✅
```

## Walkthrough

The infrastructure is automated with Terraform. The walkthrough covers:

1. Deploy AWS and GCP infrastructure with Terraform
2. Configure kubectl
3. Create the GCP credentials Kubernetes secret
4. Install cert-manager
5. Create the issuer and request a certificate

### Prerequisites

- An AWS account with permissions to create VPCs, EKS clusters, and IAM roles
- A GCP project with billing enabled
- A domain with DNS hosted or managed in Google Cloud DNS
- AWS CLI configured (`aws configure`)
- Google Cloud CLI authenticated (`gcloud auth login`)
- Terraform, kubectl, and Helm installed

### What Terraform Creates

The Terraform configuration is split into four modules:

**VPC module (`modules/vpc`)** — Creates an AWS VPC. The VPC uses a `10.0.0.0/16` CIDR block with three availability zones, public and private subnets, a NAT gateway, and an internet gateway.

**EKS module (`modules/eks`)** — Creates an EKS cluster in Auto Mode. Auto Mode manages node pools (`general-purpose` and `system`), and enables elastic load balancing and block storage.

**EKS addon module (`modules/eks-addon`)** — Creates an IAM role for cert-manager. It creates a Pod Identity association linking this role to the `cert-manager` service account in the `cert-manager` namespace. No AWS permissions policy is attached to this role — its sole purpose is to enable Pod Identity to issue the OIDC JWT that GCP WIF will accept.

**GCP WIF module (`modules/gcp-wif`)** — Handles all GCP-side configuration:

- Enables the IAM, IAM Credentials, and Cloud DNS APIs
- Creates a `cert-manager-dns` service account with `roles/dns.admin`
- Creates a Workload Identity Federation pool and OIDC provider linked to the EKS cluster's OIDC issuer URL
- The provider's `attribute_condition` restricts token acceptance to only the `cert-manager` service account in the `cert-manager` namespace — this is the primary security boundary
- The `allowed_audiences` is set to `pods.eks.amazonaws.com`, matching the audience in EKS Pod Identity tokens
- Binds the WIF pool principal to the GCP service account with `roles/iam.workloadIdentityUser`
- Outputs a JSON credential config that tells the GCP auth library how to perform the token exchange, including the Pod Identity token file path, the WIF provider audience, the STS token URL, and the service account impersonation URL

Pool and provider names include a random suffix to avoid conflicts with GCP's 30-day soft-delete retention on destroy/recreate cycles.

### Step 1: Deploy Infrastructure

Set your GCP project ID in `terraform.tfvars`:

```
gcp_project_id = "your-gcp-project-id"
gcp_region     = "us-east1"
```

Then deploy:

```bash
terraform init
terraform apply
```

This creates all AWS and GCP resources. Cluster creation typically takes 15–20 minutes.

### Step 2: Configure kubectl

```bash
aws eks update-kubeconfig \
  --region $(terraform output -raw region) \
  --name $(terraform output -raw cluster_name)
```

### Step 3: Create the GCP Credentials Secret

Terraform outputs the WIF credential config as a sensitive value. This JSON file tells the GCP auth library inside cert-manager how to exchange its Pod Identity token for a GCP access token. Create it as a Kubernetes secret:

```bash
kubectl create namespace cert-manager

terraform output -raw gcp_credential_config | kubectl create secret generic gcp-credentials \
  -n cert-manager --from-file=config.json=/dev/stdin
```

The credential config contains:

- `type: external_account` — signals the GCP auth library to use external credential exchange
- `audience` — the full WIF provider resource name
- `subject_token_type` — JWT
- `token_url` — GCP STS endpoint for the token exchange
- `service_account_impersonation_url` — endpoint to generate an access token for the `cert-manager-dns` service account
- `credential_source.file` — path to the Pod Identity token inside the pod (`/var/run/secrets/pods.eks.amazonaws.com/serviceaccount/eks-pod-identity-token`)

### Step 4: Install cert-manager

```bash
helm repo add jetstack https://charts.jetstack.io && helm repo update

helm install cert-manager jetstack/cert-manager \
  --namespace cert-manager \
  --values config/cert-manager.yaml
```

The Helm values file (`config/cert-manager.yaml`) configures cert-manager to:

- Install CRDs
- Set `GOOGLE_APPLICATION_CREDENTIALS` to `/var/run/secrets/gcp/config.json`
- Mount the `gcp-credentials` secret at `/var/run/secrets/gcp`

```yaml
installCRDs: true
extraEnv:
  - name: GOOGLE_APPLICATION_CREDENTIALS
    value: /var/run/secrets/gcp/config.json
volumes:
  - name: gcp-credentials
    secret:
      secretName: gcp-credentials
volumeMounts:
  - name: gcp-credentials
    mountPath: /var/run/secrets/gcp
    readOnly: true
```

When cert-manager starts, the GCP auth library reads the credential config, finds the Pod Identity token at the specified path, exchanges it via GCP STS, impersonates the `cert-manager-dns` service account, and uses the resulting access token for Cloud DNS API calls.

### Step 5: Create the Issuer and Request a Certificate

Generate the issuer and certificate manifest from the template:

```bash
export GCP_PROJECT_ID=<your-gcp-project-id>
export ACME_EMAIL=<your-email>
export DOMAIN=<your-domain>

envsubst < issuer-and-cert.yaml.tpl > issuer-and-cert.yaml
kubectl apply -f issuer-and-cert.yaml
```

The template creates two resources:

**ClusterIssuer** — Configures cert-manager to use Let's Encrypt's staging ACME server with a DNS-01 solver backed by Google Cloud DNS:

```yaml
apiVersion: cert-manager.io/v1
kind: ClusterIssuer
metadata:
  name: letsencrypt-staging
spec:
  acme:
    server: https://acme-staging-v02.api.letsencrypt.org/directory
    email: <your-email>
    privateKeySecretRef:
      name: letsencrypt-staging-key
    solvers:
      - dns01:
          cloudDNS:
            project: <your-gcp-project-id>
```

**Certificate** — Requests a certificate for your domain:

```yaml
apiVersion: cert-manager.io/v1
kind: Certificate
metadata:
  name: demo-cert
  namespace: default
spec:
  secretName: demo-cert-tls
  issuerRef:
    name: letsencrypt-staging
    kind: ClusterIssuer
  dnsNames:
    - "<your-domain>"
```

### Step 6: Monitor and Verify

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

The issuer should show Let's Encrypt's staging CA, confirming the full cross-cloud chain worked: EKS Pod Identity → GCP WIF token exchange → Cloud DNS TXT record creation → Let's Encrypt verification → certificate issued.

## Cleaning Up

To avoid incurring future charges, delete the resources created in this walkthrough.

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

This destroys all AWS and GCP resources. GCP soft-deletes WIF pools and providers for 30 days, but the Terraform module uses random suffixes on resource names so re-creating will never conflict with previously deleted resources.

## Conclusion

This solution demonstrated how to issue Let's Encrypt certificates using cert-manager running in EKS Auto Mode, with DNS-01 challenges solved against Google Cloud DNS — and no static credentials at any point in the chain. EKS Pod Identity injects a short-lived AWS token into the cert-manager pod, GCP Workload Identity Federation exchanges it for a GCP access token, and cert-manager uses that token to create DNS records and complete the ACME challenge.

This pattern is applicable beyond certificate management — any workload running in EKS that needs to access GCP APIs can use the same EKS Pod Identity + WIF combination to achieve keyless cross-cloud authentication.

Next steps:

- Switch from Let's Encrypt staging to production by changing the ACME server URL
- Add `renewBefore` to the Certificate resource for automatic rotation before expiry
- Scope the WIF `attribute_condition` to additional service accounts as needed
- Explore using the same WIF pattern for other GCP services (Cloud Storage, BigQuery, Pub/Sub, etc.)
