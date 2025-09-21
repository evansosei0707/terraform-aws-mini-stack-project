# Personal Terraform Tut

Small example Terraform project demonstrating:
- A VPC module (creates VPC + subnet)
- A security-group module (creates SG in the VPC)
- An EC2 module (launches an instance using the VPC/subnet and SG)
- How modules expose outputs and how the root module wires them together

## Repo file structure (top-level)
- main.tf              — root configuration: provider + module calls
- variables.tf         — root variables (aws_region, instance_type, key_name, ...)
- terraform.tfvars     — example variable values used for local runs
- outputs.tf           — root outputs (exposes module.ec2 outputs)
- modules/
  - vpc/
    - main.tf
    - variables.tf
    - outputs.tf
  - security-group/
    - main.tf
    - variables.tf
    - outputs.tf
  - ec2/
    - main.tf
    - variables.tf
    - outputs.tf

(Each module folder defines resources, declares its inputs via `variable` blocks, and exposes useful values via `output` blocks.)

## Requirements
- Terraform >= 1.0+
- AWS CLI (optional, for inspecting resources)
- AWS credentials configured (env vars or `~/.aws/credentials`)

Set AWS creds in your shell (example, Linux):
```bash
export AWS_ACCESS_KEY_ID="AKIA..."
export AWS_SECRET_ACCESS_KEY="..."
export AWS_DEFAULT_REGION="us-east-1"
```

## Quick start (local)
1. Clone and change directory:
```bash
git clone <repo-url>
cd personal-terraform-tut
```

2. Initialize modules and providers:
```bash
terraform init
```

3. Validate configuration:
```bash
terraform validate
```

4. (Optional) See what will be created:
```bash
terraform plan -out=tfplan
```

5. Apply:
```bash
terraform apply "tfplan"
# or directly: terraform apply
```

6. View outputs:
```bash
terraform output
# or a single output
terraform output instance_public_ip
```

7. Destroy when done:
```bash
terraform destroy
```

## Important concepts in this repo
- Modules are like reusable components. The root module calls child modules and passes inputs (like React props): e.g. `vpc_id = module.vpc.vpc_id`.
- Each module must declare its own `variable` blocks (module scope). Root `variables.tf` is for top-level inputs.
- Outputs inside modules (e.g. `output "vpc_id" { value = aws_vpc.this.id }`) are exposed to the caller as `module.<name>.<output>`.
- `terraform.tfvars` is a convenience for supplying root variable values automatically (e.g., `key_name`).

## Notes / gotchas
- Duplicate outputs: avoid exposing the same value under multiple root output names (confusing). Consolidate outputs in `outputs.tf`.
- EBS volumes: launching an instance from an AMI will create an EBS root volume automatically (EBS-backed AMI). To control size/type/delete behavior add a `root_block_device` in `modules/ec2/main.tf`, for example: