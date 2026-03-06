# Random suffix to avoid GCP soft-delete conflicts on destroy/recreate
resource "random_id" "suffix" {
  byte_length = 4
}

locals {
  pool_id     = "eks-wif-pool-${random_id.suffix.hex}"
  provider_id = "eks-wif-provider-${random_id.suffix.hex}"
}

# --- Enable GCP APIs ---
resource "google_project_service" "iam" {
  project            = var.gcp_project_id
  service            = "iam.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "iamcredentials" {
  project            = var.gcp_project_id
  service            = "iamcredentials.googleapis.com"
  disable_on_destroy = false
}

resource "google_project_service" "dns" {
  project            = var.gcp_project_id
  service            = "dns.googleapis.com"
  disable_on_destroy = false
}

# --- Service Account for Cert Manager DNS ---
resource "google_service_account" "cert_manager_dns" {
  account_id   = "cert-manager-dns"
  display_name = "cert-manager Cloud DNS solver"
  # amazonq-ignore-next-line
  project      = var.gcp_project_id

  depends_on = [google_project_service.iam]
}

resource "google_project_iam_member" "cert_manager_dns_admin" {
  project = var.gcp_project_id
  role    = "roles/dns.admin"
  member  = "serviceAccount:${google_service_account.cert_manager_dns.email}"
}

# --- Workload Identity Federation ---
resource "google_iam_workload_identity_pool" "eks" {
  workload_identity_pool_id = local.pool_id
  display_name              = "EKS WIF Pod Identity Pool"
  project                   = var.gcp_project_id

  depends_on = [google_project_service.iam]
}

resource "google_iam_workload_identity_pool_provider" "eks" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.eks.workload_identity_pool_id
  workload_identity_pool_provider_id = local.provider_id
  project                            = var.gcp_project_id

  attribute_mapping = {
    "google.subject"            = "assertion.sub"
    "attribute.namespace"       = "assertion['kubernetes.io']['namespace']"
    "attribute.service_account" = "assertion['kubernetes.io']['serviceaccount']['name']"
  }

  attribute_condition = "assertion['kubernetes.io']['namespace']=='cert-manager' && assertion['kubernetes.io']['serviceaccount']['name']=='cert-manager'"

  oidc {
    issuer_uri        = var.eks_oidc_issuer_url
    allowed_audiences = ["pods.eks.amazonaws.com"]
  }
}

resource "google_service_account_iam_member" "cert_manager_dns_wif_binding" {
  service_account_id = google_service_account.cert_manager_dns.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principal://iam.googleapis.com/${google_iam_workload_identity_pool.eks.name}/subject/system:serviceaccount:cert-manager:cert-manager"
}