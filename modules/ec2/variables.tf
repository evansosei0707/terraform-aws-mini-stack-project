variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t2.micro"
}

variable "subnet_id" {
  description = "Subnet ID to launch the instance in"
  type        = string
}

variable "sg_id" {
  description = "Security Group ID to attach to the instance"
  type        = string
}

variable "key_name" {
  description = "EC2 key pair name to use for the instance"
  type        = string
}
