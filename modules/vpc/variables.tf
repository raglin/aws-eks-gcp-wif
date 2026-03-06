variable "vpc_network_cidr" {
  description = "Defines the CIDR block used on Amazon VPC created for Amazon EKS."
  type        = string
}

variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "azs" {
  description = "availability zones for the vpc"
  type        = set(string)  
}

variable "cluster_vpc_public_subnets" {
  description = "list of cidrs for public subnets"
  type        = set(string)    
}

variable "cluster_vpc_private_subnets" {
  description = "list of cidrs for private subnets"
  type        = set(string)    
  
}

variable "tags" {
  description = "A map of tags to add to all resources"
  type        = map(string)
  default     = {}
}

variable "region" {
  description = "AWS region"
  type        = string
}
