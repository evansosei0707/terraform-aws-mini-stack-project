provider "aws" {
  region = var.aws_region
}

module "vpc" {
  source     = "./modules/vpc"
  vpc_cidr   = var.vpc_cidr
  subnet_cidr = var.subnet_cidr
}

module "security_group" {
  source = "./modules/security-group"
  vpc_id = module.vpc.vpc_id
}


module "ec2" {
  source        = "./modules/ec2"
  instance_type = var.instance_type
  subnet_id     = module.vpc.subnet_id
  sg_id         = module.security_group.sg_id
  key_name      = var.key_name
}

