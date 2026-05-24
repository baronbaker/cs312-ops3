output "instance_public_ip" {
  description = "Public IP of the k3s node — use for SSH and nmap verification"
  value       = aws_instance.minecraft.public_ip
}

output "instance_id" {
  description = "EC2 instance ID"
  value       = aws_instance.minecraft.id
}

output "ecr_image_uri" {
  description = "Full ECR image URI being deployed"
  value       = "${var.account_id}.dkr.ecr.${var.aws_region}.amazonaws.com/${var.ecr_repo}:${var.image_tag}"
}

output "ssh_command" {
  description = "SSH command to connect to the k3s node"
  value       = "ssh -i ~/.ssh/cs312-key.pem ec2-user@${aws_instance.minecraft.public_ip}"
}
