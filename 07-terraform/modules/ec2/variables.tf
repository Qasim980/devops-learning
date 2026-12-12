variable "instance_type" {
  type        = string
}

locals {
  instance_ami = "ami-0a1a30e5973328b45"
}

output "instance_id" {
    description = "The ID of the EC2 instance"
    value = aws_instance.this.id
}