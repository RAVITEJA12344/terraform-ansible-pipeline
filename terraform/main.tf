terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

# VPC/Subnet setup
locals {
  use_existing_vpc = var.vpc_id != ""
}

resource "aws_vpc" "this" {
  count = local.use_existing_vpc ? 0 : 1
  cidr_block = "10.77.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags = { Name = "tf-ansible-demo" }
}

resource "aws_internet_gateway" "igw" {
  count  = local.use_existing_vpc ? 0 : 1
  vpc_id = aws_vpc.this[0].id
}

resource "aws_subnet" "public" {
  count                   = local.use_existing_vpc ? 0 : 1
  vpc_id                  = aws_vpc.this[0].id
  cidr_block              = "10.77.1.0/24"
  map_public_ip_on_launch = true
  availability_zone       = data.aws_availability_zones.available.names[0]
}

resource "aws_route_table" "rt" {
  count  = local.use_existing_vpc ? 0 : 1
  vpc_id = aws_vpc.this[0].id
}

resource "aws_route" "igw_route" {
  count                  = local.use_existing_vpc ? 0 : 1
  route_table_id         = aws_route_table.rt[0].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.igw[0].id
}

resource "aws_route_table_association" "a" {
  count          = local.use_existing_vpc ? 0 : 1
  subnet_id      = aws_subnet.public[0].id
  route_table_id = aws_route_table.rt[0].id
}

data "aws_availability_zones" "available" {}

data "aws_vpc" "existing" {
  count = local.use_existing_vpc ? 1 : 0
  id    = var.vpc_id
}

locals {
  vpc_id    = local.use_existing_vpc ? data.aws_vpc.existing[0].id : aws_vpc.this[0].id
  subnet_id = local.use_existing_vpc ? null : aws_subnet.public[0].id
}

# Key Pair
resource "aws_key_pair" "ci" {
  key_name   = "tf-ansible-ci-key"
  public_key = var.public_key
}

# Security Groups
resource "aws_security_group" "frontend_sg" {
  name        = "frontend-sg"
  description = "Allow SSH and HTTP"
  vpc_id      = local.vpc_id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "backend_sg" {
  name        = "backend-sg"
  description = "Allow SSH and Netdata 19999 from frontend"
  vpc_id      = local.vpc_id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description    = "Netdata"
    from_port      = 19999
    to_port        = 19999
    protocol       = "tcp"
    security_groups = [aws_security_group.frontend_sg.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# AMIs
data "aws_ami" "amzn2" {
  most_recent = true
  owners      = ["137112412989"]
  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }
}

data "aws_ami" "ubuntu_2104" {
  most_recent = true
  owners      = ["099720109477"]
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-hirsute-21.04-amd64-server-*"]
  }
}

# Instances
resource "aws_instance" "c8" {
  ami                         = data.aws_ami.amzn2.id
  instance_type               = var.instance_type
  subnet_id                   = local.subnet_id != null ? local.subnet_id : null
  associate_public_ip_address = true
  key_name                    = aws_key_pair.ci.key_name
  vpc_security_group_ids      = [aws_security_group.frontend_sg.id]
  user_data = <<-EOF
              #!/bin/bash
              hostnamectl set-hostname c8.local
              EOF
  tags = {
    Name = "c8.local"
    Role = "frontend"
  }
}

resource "aws_instance" "u21" {
  ami                         = data.aws_ami.ubuntu_2104.id
  instance_type               = var.instance_type
  subnet_id                   = local.subnet_id != null ? local.subnet_id : null
  associate_public_ip_address = true
  key_name                    = aws_key_pair.ci.key_name
  vpc_security_group_ids      = [aws_security_group.backend_sg.id]
  user_data = <<-EOF
              #!/bin/bash
              hostnamectl set-hostname u21.local
              EOF
  tags = {
    Name = "u21.local"
    Role = "backend"
  }
}

resource "local_file" "inventory" {
  filename = "${path.module}/inventory.ini"
  content = templatefile("${path.module}/inventory.tmpl", {
    c8_public_ip  = aws_instance.c8.public_ip
    c8_private_ip = aws_instance.c8.private_ip
    u21_public_ip = aws_instance.u21.public_ip
    u21_private_ip = aws_instance.u21.private_ip
  })
}
