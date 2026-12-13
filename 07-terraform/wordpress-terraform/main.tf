terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws" # Download the AWS provider from the Terraform registry
      version = "~> 6.0"
    }
  }
}

# Configure the AWS Provider
provider "aws" {
  region = var.aws_region # Specify the AWS region

  # Applied automatically to every resource this provider creates
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      Owner       = var.owner
      ManagedBy   = "terraform" # changed from "console": this is the before-and-after
    }
  }
}

# Create an EC2 instance for WordPress

resource "aws_instance" "wordpress" {
  ami           = "ami-00283b13c0c9ad59e"
  instance_type = var.instance_type
  key_name     = var.key_name
  associate_public_ip_address = true

  # Associate the security group with the instance
  vpc_security_group_ids = [aws_security_group.wordpress.id]

  # User data script to install WordPress
  user_data                   = file("${path.module}/user_data.sh")
  user_data_replace_on_change = true

  tags = {
    Name = "${var.project_name}-ec2"
  }
}