output "cluster_name" {
  description = "EKS cluster endpoint"
  value       = aws_eks_cluster.eks_wf_demo.name
}

output "cluster_endpoint" {
  description = "EKS cluster endpoint"
  value       = aws_eks_cluster.eks_wf_demo.endpoint
}

output "oidc_issuer_url" {
  description = "OIDC issuer URL for the EKS cluster"
  value       = aws_eks_cluster.eks_wf_demo.identity[0].oidc[0].issuer
}
