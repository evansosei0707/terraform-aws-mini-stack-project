resource "aws_instance" "this" {
  ami                    = "ami-08c40ec9ead489470" # Amazon Linux 2 (us-east-1)
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [var.sg_id]
  key_name               = var.key_name

  tags = { Name = "mini-ec2" }
}

output "public_ip" {
  value = aws_instance.this.public_ip
}

output "id" {
  value = aws_instance.this.id
}
