output "instance_id" {
  description = "ID of the WordPress EC2 instance"
  value       = aws_instance.wordpress.id
}

output "public_ip" {
  description = "Public IP of the WordPress server"
  value       = aws_instance.wordpress.public_ip
}

output "wordpress_url" {
  description = "Open this in your browser"
  value       = "http://${aws_instance.wordpress.public_ip}"
}

output "ssh_command" {
  description = "Command to SSH into the server"
  value       = "ssh -i wordpress-terraform-key.pem ubuntu@${aws_instance.wordpress.public_ip}"
}