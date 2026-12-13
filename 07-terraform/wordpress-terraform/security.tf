locals {
  # Each rule written once, as data. Adding HTTPS later = one new line.
  ingress_rules = {
    http = { port = 80, cidr = "0.0.0.0/0", description = "Public web traffic" }
    ssh  = { port = 22, cidr = var.my_ip_cidr, description = "Admin SSH" }
  }
}

resource "aws_security_group" "wordpress" {
  name        = "${var.project_name}-sg"
  description = "Allow HTTP from anywhere and SSH from my IP"

  tags = {
    Name = "${var.project_name}-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "this" {
  for_each = local.ingress_rules # loop over the map: once for "http", once for "ssh"

  security_group_id = aws_security_group.wordpress.id
  description       = each.value.description # each.value = the current item's settings
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.wordpress.id
  description       = "Allow all outbound (apt, WordPress download)"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}