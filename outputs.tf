output "cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks.cluster_name
}

output "region" {
  description = "AWS region"
  value       = data.aws_region.current.id
}

output "gcp_credential_config" {
  description = "JSON credential config for WIF - use this to create the K8s secret"
  sensitive   = true
  value       = module.gcp_wif.gcp_credential_config
}

output "KUBE_CONFIG_UPDATE_COMMAND" {
  description = "Command to update kubeconfig"
  value = "aws eks --region ${data.aws_region.current.id} update-kubeconfig --name ${var.cluster_name}"
}
