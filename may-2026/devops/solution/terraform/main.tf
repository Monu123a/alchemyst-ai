terraform {
  required_version = ">= 1.0.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# --- VPC & Networking ---

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "alchemyst-hiring-vpc"
  }
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = "${var.aws_region}a"
  map_public_ip_on_launch = true

  tags = {
    Name = "alchemyst-public-subnet"
  }
}

resource "aws_subnet" "private" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidr
  availability_zone = "${var.aws_region}a"

  tags = {
    Name = "alchemyst-private-subnet"
  }
}

# --- Internet & NAT Gateways ---

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "alchemyst-igw"
  }
}

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "alchemyst-nat-eip"
  }
}

resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public.id

  tags = {
    Name = "alchemyst-nat-gateway"
  }

  depends_on = [aws_internet_gateway.igw]
}

# --- Route Tables ---

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "alchemyst-public-rt"
  }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }

  tags = {
    Name = "alchemyst-private-rt"
  }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}

# --- Security Groups ---

# Security Group for the API Gateway Engine VM (Public Subnet)
resource "aws_security_group" "gateway" {
  name        = "alchemyst-gateway-sg"
  description = "Allow public HTTP traffic to API Gateway and private WebSocket traffic from workers"
  vpc_id      = aws_vpc.main.id

  # Expose HTTP Trigger endpoint publicly
  ingress {
    description = "Public HTTP JSON API"
    from_port   = 3111
    to_port     = 3111
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow internal workers in the VPC to connect to the WebSocket control plane
  ingress {
    description = "Internal WebSocket worker bridge"
    from_port   = 49134
    to_port     = 49134
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }

  # Allow management SSH access (Restrict to trusted IPs in production)
  ingress {
    description = "SSH Management"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Egress: Allow all outbound connections
  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = {
    Name = "alchemyst-gateway-sg"
  }
}

# Security Group for the Workers in the Private Subnet
resource "aws_security_group" "worker" {
  name        = "alchemyst-worker-sg"
  description = "No public ingress; allow SSH from VPC"
  vpc_id      = aws_vpc.main.id

  # Allow SSH from instances in the VPC (e.g. gateway as bastion host)
  ingress {
    description = "SSH from VPC"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.main.cidr_block]
  }

  # Egress: Allow all outbound connections (crucial for installing dependencies, downloading model weights)
  egress {
    from_port        = 0
    to_port          = 0
    protocol         = "-1"
    cidr_blocks      = ["0.0.0.0/0"]
    ipv6_cidr_blocks = ["::/0"]
  }

  tags = {
    Name = "alchemyst-worker-sg"
  }
}

# --- EC2 Compute Instances ---

# Central Engine VM (API Gateway)
resource "aws_instance" "engine" {
  ami                    = var.ubuntu_ami
  instance_type          = var.engine_instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.gateway.id]
  key_name               = var.key_name

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  tags = {
    Name = "alchemyst-engine-gateway"
  }
}

# Caller Worker VM
resource "aws_instance" "caller" {
  ami                    = var.ubuntu_ami
  instance_type          = var.caller_instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.worker.id]
  key_name               = var.key_name

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  tags = {
    Name = "alchemyst-caller-worker"
  }
}

# Inference Worker VM
resource "aws_instance" "inference" {
  ami                    = var.ubuntu_ami
  instance_type          = var.inference_instance_type
  subnet_id              = aws_subnet.private.id
  vpc_security_group_ids = [aws_security_group.worker.id]
  key_name               = var.key_name

  root_block_device {
    volume_size = 30 # Extra disk space for storing models and datasets
    volume_type = "gp3"
  }

  tags = {
    Name = "alchemyst-inference-worker"
  }
}
