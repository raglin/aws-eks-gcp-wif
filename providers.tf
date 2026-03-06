provider "aws" {
  region = "eu-west-2"
}

provider "google" {
  project = var.gcp_project_id
}

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.35.0"
    }
    google = {
      source  = "hashicorp/google"
      version = "7.22.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "2.9.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.8.1"
    }
  }
}
