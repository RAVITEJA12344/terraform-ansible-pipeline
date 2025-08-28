variable "region" {
  description = "AWS region"
  type        = string
}

variable "vpc_id" {
  description = "Existing VPC ID (optional). If unset, a new VPC will be created."
  type        = string
  default     = ""
}

variable "public_key" {
  description = "SSH public key material for EC2 key pair (ssh-rsa ...)"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "create_network" {
  description = "Whether to create a VPC & subnet"
  type        = bool
  default     = true
}
