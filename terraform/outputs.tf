output "instance_id" {
  description = "EC2 instance ID of the Minecraft server."
  value       = aws_instance.minecraft.id
}

output "public_ip" {
  description = "Public IPv4 address. Use this for SSH and nmap verification."
  value       = aws_instance.minecraft.public_ip
}

output "public_dns" {
  description = "Public DNS hostname of the instance."
  value       = aws_instance.minecraft.public_dns
}

output "security_group_id" {
  description = "ID of the Minecraft security group."
  value       = aws_security_group.minecraft.id
}

output "nmap_command" {
  description = "Ready-to-run nmap command for rubric checkpoint 2."
  value       = "nmap -sV -Pn -p T:25565 ${aws_instance.minecraft.public_ip}"
}

output "ssh_command" {
  description = "SSH command to connect to the instance."
  value       = "ssh -i ~/.ssh/cs312-key.pem ec2-user@${aws_instance.minecraft.public_ip}"
}
