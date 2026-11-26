variable "aws_region" {
  type    = string
  default = "eu-west-1"
}

variable "environment" {
  type    = string
  default = "staging"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "container_image" {
  type    = string
  default = "ghcr.io/OWNER/REPO:latest"
}

variable "allowed_ssh_cidr" {
  type        = string
  default     = "0.0.0.0/0"
  description = "Restrict this CIDR in production"
}
