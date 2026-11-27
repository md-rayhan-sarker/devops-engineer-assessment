output "instance_public_ip" {
  value = aws_instance.app.public_ip
}

output "health_url" {
  value = "http://${aws_instance.app.public_ip}:8080/health"
}

output "cloudwatch_log_group" {
  value = aws_cloudwatch_log_group.app.name
}
