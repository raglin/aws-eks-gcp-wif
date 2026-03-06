variable "gcp_project_id" {
  type = string
}

variable "gcp_region" {
  type    = string
  default = "us-east1"
}

variable "eks_oidc_issuer_url" {
  description = "OIDC issuer URL from the EKS cluster"
  type        = string
}
