variable "aws_region" {
  type        = string
  description = "The target AWS region for deployment"
  default     = "us-east-1"
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR block for the VPC"
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  type        = string
  description = "CIDR block for the public subnet"
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  type        = string
  description = "CIDR block for the private subnet"
  default     = "10.0.2.0/24"
}

variable "ubuntu_ami" {
  type        = string
  description = "Ubuntu 22.04 LTS AMI ID. Defaults to standard x86_64 in us-east-1. If deploying to another region, please update this."
  default     = "ami-0c7217cdde317cfec"
}

variable "key_name" {
  type        = string
  description = "Name of the AWS key pair for SSH access"
  default     = "alchemyst-deploy-key"
}

variable "engine_instance_type" {
  type        = string
  description = "EC2 instance type for the engine (API gateway)"
  default     = "t3.micro"
}

variable "caller_instance_type" {
  type        = string
  description = "EC2 instance type for the caller worker"
  default     = "t3.micro"
}

variable "inference_instance_type" {
  type        = string
  description = "EC2 instance type for the inference worker (PyTorch & Gemma-3)"
  default     = "t3.medium"
}
