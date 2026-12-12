resource "aws_instance" "this" {
  ami                     = "ami-0a1a30e5973328b45"
  instance_type           = local.instance_ami
}

resource "aws_instance" "import" {
  ami                     = "ami-0a1a30e5973328b45"
  instance_type           = var.instance_type
    tags = {
    Name = "terraform-import"
    }
} 