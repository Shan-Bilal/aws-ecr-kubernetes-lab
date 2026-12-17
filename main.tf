terraform {
  required_version = ">= 1.5, < 2.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "eu-central-1"
}

resource "aws_ecr_repository" "lab" {
  name                 = "kubernetes-ecr-lab"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = false

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Project     = "kubernetes-ecr-lab"
    Environment = "lab"
  }
}

output "repository_url" {
  description = "Private image repository address; contains the AWS account ID."
  value       = aws_ecr_repository.lab.repository_url
}
