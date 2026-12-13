variable "aws_region" {
  description = "The AWS region to deploy resources in"
  type        = string
  default     = "eu-west-2"
}

variable "project_name" {
  description = "The name of the project"
  type        = string
  default     = "wordpress-terraform"
}

# Variables for tags for my resources

variable "environment" {
  description = "The environment for the resources (e.g., dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "owner" {
  description = "The owner of the resources"
  type        = string
  default     = "qasim"
}

variable "instance_type" {
  description = "The type of EC2 instance to use for the WordPress server"
  type        = string
  default     = "t3.micro"
}

variable "key_name" {
  description = "The name of the SSH key pair to use for the EC2 instance"
  type        = string
  default     = "wordpress-terraform-key"
}

variable "my_ip_cidr" {
  description = "Your IP address in CIDR notation (e.g., 192.168.1.0/24), allowed to SSH"
  type        = string
}