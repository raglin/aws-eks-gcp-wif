variable "name" {
  description = "Name of the demo"
  type        = string
  default     = "demo-eks-wf"
}

variable "env" {
  description = "Name of the environment"
  type        = string
  default     = "demo"
}

variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
  default     = "eks-wf-demo"
}

variable "cluster_version" {
  description = "EKS cluster version."
  type        = string
  default     = "1.35"
}

variable "cluster_vpc_network_cidr" {
  description = "Defines the CIDR block used on Amazon VPC created for Amazon EKS."
  type        = string
  default     = "10.0.0.0/16"
}

variable "gcp_project_id" {
  description = "GCP project ID"
  type        = string
}

variable "gcp_region" {
  description = "GCP region"
  type        = string
  default     = "us-east1"
}