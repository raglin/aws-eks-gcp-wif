output "workload_identity_pool_id" {
  value = google_iam_workload_identity_pool.eks.workload_identity_pool_id
}

output "workload_identity_pool_provider_id" {
  value = google_iam_workload_identity_pool_provider.eks.workload_identity_pool_provider_id
}

output "gcp_credential_config" {
  description = "JSON credential config for WIF - use this to create the K8s secret"
  sensitive   = true
  value = jsonencode({
    type                           = "external_account"
    audience                       = "//iam.googleapis.com/${google_iam_workload_identity_pool.eks.name}/providers/${google_iam_workload_identity_pool_provider.eks.workload_identity_pool_provider_id}"
    subject_token_type             = "urn:ietf:params:oauth:token-type:jwt"
    token_url                      = "https://sts.googleapis.com/v1/token"
    service_account_impersonation_url = "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/${google_service_account.cert_manager_dns.email}:generateAccessToken"
    credential_source = {
      file = "/var/run/secrets/pods.eks.amazonaws.com/serviceaccount/eks-pod-identity-token"
      format = {
        type = "text"
      }
    }
  })
}
