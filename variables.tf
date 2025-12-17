variable "aws_region" {
  description = "AWS region to deploy to"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "subnet_cidr" {
  description = "CIDR block for the subnet"
  type        = string
  default     = "10.0.1.0/24"
}



variable "availability_zone" {
  type    = string
  default = "us-east-1a"
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "key_name" {
  description = "Name of an existing EC2 key pair"
  type        = string
}

variable "allowed_ssh_cidr" {
  description = "CIDR block allowed to SSH to instances (override to restrict)."
  type        = list(string)
  default     = ["154.160.23.253/32"]
}

variable "tags" {
  description = "Map of tags to apply to resources"
  type        = map(string)
  default     = {
    Owner       = "terraform-user"
    Environment = "dev"
    Project     = "personal-terraform-tut"
  }
}
