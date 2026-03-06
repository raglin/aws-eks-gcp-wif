output "cluster_vpc_id" {
  description = "The ID of the cluster VPC"
  value       = module.cluster_vpc.vpc_id
}

output "cluster_vpc_cidr_block" {
  description = "The CIDR block of the cluster VPC"
  value       = module.cluster_vpc.vpc_cidr_block
}

output "cluster_private_subnets" {
  description = "List of IDs of private subnets in the cluster VPC"
  value       = module.cluster_vpc.private_subnets
}

output "cluster_public_subnets" {
  description = "List of IDs of public subnets in the cluster VPC"
  value       = module.cluster_vpc.public_subnets
}

output "cluster_public_route_table_ids" {
  description = "List of IDs of public route tables in the cluster VPC"
  value       = module.cluster_vpc.public_route_table_ids
}

output "cluster_route_table_ids" {
  description = "List of all route table ids for cluster vpc"
  value       = concat([module.cluster_vpc.default_route_table_id], module.cluster_vpc.public_route_table_ids, module.cluster_vpc.private_route_table_ids)
}
