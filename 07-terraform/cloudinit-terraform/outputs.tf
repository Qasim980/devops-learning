output "public_ip" {
  description = "Public IP of the web server"
  value       = aws_instance.web.public_ip
}

output "website_url" {
  description = "Open this in a browser"
  value       = "http://${aws_instance.web.public_ip}"
}

output "ssh_command" {
  description = "Command to SSH into the instance"
  value       = "ssh -i <your-key>.pem ubuntu@${aws_instance.web.public_ip}"
}