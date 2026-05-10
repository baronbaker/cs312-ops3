terraform {
  required_version = ">= 1.3.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # STATE: Local backend — intentional for AWS Academy.
  # Academy credentials rotate every session, making S3 remote state impractical
  # (session tokens invalidate mid-run). terraform.tfstate lives on the operator's
  # machine and is excluded from version control via .gitignore.
  # Tradeoff: no shared state or locking. Acceptable for a single-operator assignment;
  # a production team would use S3 + DynamoDB locking.
  backend "local" {}
}

provider "aws" {
  region = var.aws_region
}

resource "aws_security_group" "minecraft" {
  name        = "minecraft-sg"
  description = "Allow SSH from operator and Minecraft from anywhere"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH from operator"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.your_ip]
  }

  ingress {
    description = "Minecraft clients"
    from_port   = 25565
    to_port     = 25565
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name    = "minecraft-sg"
    Project = "cs312-ops3"
  }
}

resource "aws_instance" "minecraft" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  key_name                    = var.key_name
  associate_public_ip_address = true

  vpc_security_group_ids = [aws_security_group.minecraft.id]

  iam_instance_profile = var.instance_profile

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    delete_on_termination = true
  }

  user_data = <<-USERDATA
    #!/bin/bash
    set -e
    dnf update -y
    dnf install -y python3-pip git
    pip3 install ansible
  USERDATA

  tags = {
    Name    = "minecraft-server"
    Project = "cs312-ops3"
  }
}

resource "null_resource" "ansible" {
  depends_on = [aws_instance.minecraft]

  triggers = {
    instance_id = aws_instance.minecraft.id
  }

  provisioner "local-exec" {
    command = <<-EOT
      echo "Waiting for SSH to be available..."
      sleep 60

      ANSIBLE_HOST_KEY_CHECKING=False ansible-playbook \
        -i "${aws_instance.minecraft.public_ip}," \
        --private-key ${var.key_path} \
        -u ec2-user \
        -e "ecr_registry=${var.ecr_registry}" \
        -e "ecr_repo=${var.ecr_repo}" \
        -e "image_tag=${var.image_tag}" \
        -e "s3_bucket=${var.s3_bucket}" \
        -e "aws_region=${var.aws_region}" \
        ../ansible/playbook.yml
    EOT
  }
}
