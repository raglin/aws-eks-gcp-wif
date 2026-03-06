data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_region" "current" {}

locals {
  tags = {
    env      = var.env
    app_name = var.name
  }

  cluster_vpc_private_subnets = [for k, v in local.azs : cidrsubnet(var.cluster_vpc_network_cidr, 3, k + 3)]
  cluster_vpc_public_subnets  = [for k, v in local.azs : cidrsubnet(var.cluster_vpc_network_cidr, 3, k)]
  azs                         = slice(data.aws_availability_zones.available.names, 0, 3)
}

# VPC Module - Creates AWS VPC
module "vpc" {
  source = "./modules/vpc"

  vpc_network_cidr            = var.cluster_vpc_network_cidr
  # FIX THIS, the subnets are reversed
  cluster_vpc_public_subnets  = local.cluster_vpc_private_subnets
  cluster_vpc_private_subnets = local.cluster_vpc_public_subnets
  azs                         = local.azs
  cluster_name                = var.cluster_name
  region                      = data.aws_region.current.id
  tags                        = local.tags
}

# EKS Module - Creates the Amazon EKS cluster
module "eks" {
  source = "./modules/eks"

  cluster_name               = var.cluster_name
  cluster_version            = var.cluster_version
  subnet_ids                 = module.vpc.cluster_private_subnets
  tags                       = local.tags

  depends_on = [module.vpc]
}

# Configure EKS Cluster with required addons
module "eks_addons" {
  source       = "./modules/eks-addon"
  cluster_name = var.cluster_name

  depends_on = [module.eks]
}

# GCP Workload Identity Federation
module "gcp_wif" {
  source = "./modules/gcp-wif"

  gcp_project_id      = var.gcp_project_id
  gcp_region          = var.gcp_region
  eks_oidc_issuer_url = module.eks.oidc_issuer_url

  depends_on = [module.eks]
}