variable "aws_region" {
  type        = string
  description = "AWS region to deploy all resources into."
  default     = "us-east-1"
}

variable "vpc_id" {
  type        = string
  description = "ID of the VPC to place the instance and security group in. Use the default VPC."
  default     = "vpc-09ff348121677bf37"
}

variable "subnet_id" {
  type        = string
  description = "ID of a public subnet inside the VPC. Instance receives a public IP on this subnet."
  default     = "subnet-09d998193c370f300"
}

variable "ami_id" {
  type        = string
  description = "AMI for the EC2 instance. Amazon Linux 2023 in us-east-1 (HVM, x86_64, gp3)."
  default     = "ami-0c101f26f147fa7fd"
}

variable "instance_type" {
  type        = string
  description = "EC2 instance type. t3.small keeps costs low while handling Minecraft's JVM heap."
  default     = "t3.small"
}

variable "key_name" {
  type        = string
  description = "Name of the EC2 key pair used for SSH access. Must already exist in AWS."
  default     = "cs312-key"
}

variable "key_path" {
  type        = string
  description = "Local path to the .pem file for the key pair. Used by the Ansible local-exec provisioner."
  default     = "~/.ssh/cs312-key.pem"
}

variable "instance_profile" {
  type        = string
  description = "Name of the pre-existing IAM instance profile to attach. Grants ECR pull and S3 write via LabRole — no credentials on disk."
  default     = "LabInstanceProfile"
}

variable "ecr_registry" {
  type        = string
  description = "ECR registry hostname (account ID + region). Used by Ansible to authenticate and pull."
  default     = "386459964106.dkr.ecr.us-east-1.amazonaws.com"
}

variable "ecr_repo" {
  type        = string
  description = "ECR repository name for the Minecraft image."
  default     = "minecraft-server"
}

variable "image_tag" {
  type        = string
  description = "Image tag to deploy. Pin this to a specific build tag; bump it to roll forward."
  default     = "mc-1.21.1-build1"
}

variable "s3_bucket" {
  type        = string
  description = "S3 bucket name used for world data backups and restores."
  default     = "baron-mc-backups-1777252864"
}

variable "your_ip" {
  type        = string
  description = "Your public IP in CIDR notation (e.g. 1.2.3.4/32). SSH inbound is restricted to this address."
  default     = "76.115.202.6/32"
}
