output "ec2_public_ip" {
  description = "IP publico da EC2."
  value       = aws_instance.kubernetes.public_ip
}

output "ec2_public_dns" {
  description = "DNS publico da EC2."
  value       = aws_instance.kubernetes.public_dns
}

output "security_group_id" {
  description = "Security Group que o pipeline usa para liberar SSH temporario."
  value       = aws_security_group.ec2.id
}

output "ssh_user" {
  description = "Usuario padrao da AMI Ubuntu."
  value       = "ubuntu"
}

output "github_actions_role_arn" {
  description = "Role assumida pelo GitHub Actions via OIDC."
  value       = aws_iam_role.github_actions.arn
}
