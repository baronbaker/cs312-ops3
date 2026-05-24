variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name prefix for all resources"
  type        = string
  default     = "minecraft-k3s"
}

variable "instance_type" {
  description = "EC2 instance type. t3.medium required: k3s overhead (~500MB) + Minecraft JVM (1GB+)"
  type        = string
  default     = "t3.medium"
}

variable "key_name" {
  description = "EC2 key pair name (must exist in AWS)"
  type        = string
  default     = "cs312-key"
}

variable "ssh_source_cidr" {
  description = "CIDR allowed to SSH. Restrict to your IP, e.g. 1.2.3.4/32"
  type        = string
  # Default allows any — override with your public IP for production
  default     = "0.0.0.0/0"
}

variable "account_id" {
  description = "AWS account ID for ECR URI"
  type        = string
  default     = "386459964106"
}

variable "ecr_repo" {
  description = "ECR repository name"
  type        = string
  default     = "minecraft-server"
}

variable "image_tag" {
  description = "Pinned ECR image tag to deploy (never use 'latest')"
  type        = string
  default     = "mc-1.21.4-build1"
}

variable "s3_bucket" {
  description = "S3 bucket for world backups (must already exist)"
  type        = string
  default     = "baron-mc-backups"
}

variable "minecraft_motd" {
  description = "Minecraft server MOTD (must include name/student ID for demo)"
  type        = string
  default     = "Baron bakerbar - CS312 Ops4 K3s"
}
