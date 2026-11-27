variable "aws_region" {
  type    = string
  default = "eu-north-1"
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
  default = "ghcr.io/md-rayhan-sarker/devops-engineer-assessment:latest"
}
