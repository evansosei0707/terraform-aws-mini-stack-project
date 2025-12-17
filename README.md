# Personal Terraform Tut — Full Project Explanation

This README is a comprehensive, file-by-file walkthrough of the `personal-terraform-tut` Terraform project. It documents every file in the root module and child modules, explains what Terraform commands do and why they are used, and describes the backend (S3 + DynamoDB) and state management in detail. The goal is to help you learn/relearn Terraform by showing how the pieces fit together and why each decision exists in this repository.

Use the table of contents below to jump to sections.

**Table of Contents**
- **Overview**: what this project deploys and its high-level design
- **Top-level files**: detailed explanation for each root file (line-level concepts)
- **Modules**: what each module does and how it exposes values
- **State & Backend**: how `backend.tf`, S3 and DynamoDB work and why they are used
- **Commands**: full list of important `terraform` and `aws` CLI commands with purpose and examples
- **Security & Best Practices**: production-focused recommendations and notes about changes made in this repo
- **Appendix**: troubleshooting, common errors, and quick references

---

**Overview**
- Purpose: create a minimal, reusable AWS environment: a VPC with a public subnet, a security group allowing SSH (configurable), and an EC2 instance launched in the subnet and attached to the security group.
- Structure: the root module contains the provider configuration, wiring of variables, and module calls. Child modules live under `modules/` and encapsulate resources for VPC, Security Group, and EC2.

High-level flow:
- `terraform init` loads providers and modules.
- `terraform plan` builds a dependency graph and shows desired changes.
- `terraform apply` executes changes to match the configuration.
- State is stored remotely in S3 (when configured), and DynamoDB is used to lock the state during operations to prevent concurrent writes.

---

**Top-level files (root module)**

- `main.tf` — root wiring and provider

  - Purpose: configure the AWS provider and call three local modules (`vpc`, `security_group`, and `ec2`). The root module acts as the orchestrator: it passes inputs (variables) to modules and consumes module outputs to wire resources together.

  - Key blocks in this repo's `main.tf`:
    - `provider "aws" { region = var.aws_region }`
      - Tells Terraform which provider to use (AWS) and which region to target. The provider handles authentication and API calls.
    - `module "vpc" { source = "./modules/vpc" vpc_cidr = var.vpc_cidr subnet_cidr = var.subnet_cidr availability_zone = var.availability_zone tags = var.tags }`
      - Calls the VPC module and forwards variables from root `variables.tf`.
    - `module "security_group" { source = "./modules/security-group" vpc_id = module.vpc.vpc_id allowed_ssh_cidr = var.allowed_ssh_cidr tags = var.tags }`
      - Calls the security-group module and passes `vpc_id` using the VPC module's output `module.vpc.vpc_id`. This is the standard pattern for wiring modules together.
    - `module "ec2" { source = "./modules/ec2" instance_type = var.instance_type subnet_id = module.vpc.subnet_id sg_id = module.security_group.sg_id key_name = var.key_name availability_zone = var.availability_zone tags = var.tags }`
      - Launches the EC2 instance using the subnet and security group created by the other modules. The EC2 module uses a `data "aws_ami"` lookup (see module docs) for portability.

- `variables.tf` — root inputs

  - Purpose: declare top-level variables consumed by `main.tf` and passed into modules.

  - Important variables in this repo:
    - `aws_region` — AWS region (default `us-east-1`). Controls where resources are created.
    - `vpc_cidr` and `subnet_cidr` — network addressing for VPC/subnet.
    - `availability_zone` — AZ to create the subnet in; controlling AZ helps avoid instance-type availability problems.
    - `instance_type` — EC2 flavor (default `t3.micro` in this repo).
    - `key_name` — name of an existing EC2 key pair in AWS used for SSH.
    - `allowed_ssh_cidr` — list of CIDR blocks allowed to SSH; default is your lab IP but you must override for production.
    - `tags` — map of tags applied to resources (Owner, Environment, Project). Using a single `tags` variable ensures consistent tagging.

  - Why variables: Variables make the configuration reusable, templated, and parameterized. You can override them with `terraform.tfvars`, `-var` CLI flags, or environment variables.

- `outputs.tf` — root outputs

  - Purpose: expose values from the root module after apply. Typical outputs include the EC2 instance public IP and ID.

  - Example outputs in this repo:
    - `instance_public_ip = module.ec2.public_ip`
    - `instance_id = module.ec2.id`

  - Why outputs: they allow humans and automation to consume important values (for SSH, DNS records, or pipeline integration).

- `terraform.tfvars` — example local overrides

  - Purpose: supply concrete values for variables when running Terraform locally. This file is auto-loaded by Terraform if present.
  - Note: Do not commit secrets to `terraform.tfvars` in real projects.

- `backend.tf` — backend configuration template

  - Purpose: configure the Terraform backend. In this repo `backend.tf` contains an S3 backend block as a template. When you run `terraform init -backend-config=...`, Terraform will configure the S3 backend for remote state and locking (DynamoDB table).

  - See the dedicated **State & Backend** section below for an in-depth explanation.

- `versions.tf` — provider and terraform version constraints

  - Purpose: pin Terraform and provider versions to make runs reproducible.
  - Example from this repo:
    ```hcl
    terraform {
      required_version = ">= 1.0, < 2.0"
      required_providers {
        aws = { source = "hashicorp/aws" version = "~> 5.0" }
      }
    }
    ```
  - Lock file (`terraform.lock.hcl`) stores the exact provider binaries used (helps with reproducible installs). Running `terraform init -upgrade` updates this lock file if constraints differ from the locked version.

- `tfplan` (binary plan) — saved when you run `terraform plan -out=tfplan`

  - Purpose: a saved plan file ensures `terraform apply tfplan` will apply exactly the actions you reviewed earlier with `terraform plan`.

- `terraform.tfstate` and `terraform.tfstate.backup`

  - Purpose: state files map Terraform resources to real cloud provider IDs and track metadata. Local state is fine for experiments, but remote state is essential for collaboration.

---

**Modules (in `modules/`)**

Each module encapsulates a small, focused set of resources, declares its inputs (via `variable` blocks), and exposes useful outputs.

- `modules/vpc`

  - Files: `main.tf`, `variables.tf`.
  - What it creates:
    - `aws_vpc.this` — VPC with `cidr_block = var.vpc_cidr`.
    - `aws_internet_gateway.this` — Internet gateway attached to the VPC.
    - `aws_subnet.this` — Subnet in `var.availability_zone` with `map_public_ip_on_launch = true`.
    - `aws_route_table.this` & `aws_route_table_association.this` — route table and association with default route to IGW.
  - Outputs:
    - `subnet_id = aws_subnet.this.id`
    - `vpc_id = aws_vpc.this.id`
  - Reasoning: VPC module encapsulates networking so other modules can reference a single `subnet_id` or `vpc_id` without worrying about creation details.

- `modules/security-group`

  - Files: `main.tf`, `variables.tf`.
  - What it creates:
    - `aws_security_group.this` — a security group in the provided VPC (`var.vpc_id`) with an ingress rule for SSH using `var.allowed_ssh_cidr` and a permissive egress rule.
  - Exports:
    - `sg_id = aws_security_group.this.id`
  - Improvements made in this repo:
    - `allowed_ssh_cidr` is a `list(string)` to allow multiple CIDR entries and prevent accidental `0.0.0.0/0` in production.
    - `tags` support ensures we tag the SG consistently.

- `modules/ec2`

  - Files: `main.tf`, `variables.tf`.
  - What it creates:
    - Uses `data "aws_ami" "amazon_linux2"` to find the most recent Amazon Linux 2 AMI for the region.
    - `aws_instance.this` — an EC2 instance launched in `var.subnet_id` with the security group `var.sg_id`, `var.instance_type`, and `key_name`.
  - Outputs:
    - `public_ip` and `id`.
  - Improvements made:
    - Replaced a hard-coded AMI with a `data` lookup so the module is region-agnostic and won't fail when AMI IDs differ between regions.
    - Added `tags` support and consistent naming.

---

**State & Backend — how `backend.tf` / S3 + DynamoDB work**

This is crucial for production: the Terraform state contains the authoritative mapping from Terraform resources to cloud provider resources (IDs, attributes, dependencies). If state is lost or corrupted, Terraform can no longer safely determine what to create, update, or delete.

Why remote state (S3) + locking (DynamoDB)?
- Centralized state: S3 stores a single source of truth that every operator and CI job can access.
- Concurrency safety: DynamoDB provides a locking mechanism. When Terraform runs, it obtains a lock in the DynamoDB table — concurrent runs will wait or fail rather than corrupting state.
- Durability + Versioning: S3 with versioning retains previous state copies for recovery.
- Encryption & IAM: S3 objects can be encrypted with SSE-S3 or SSE-KMS, and access can be controlled with IAM policies.

How it is configured here
- `backend.tf` contains a `backend "s3"` block. The repo keeps placeholder values to avoid committing environment-specific names.
- At `terraform init` time you pass backend config values (bucket, key, region, dynamodb_table) either via `-backend-config` flags or via a `backend.hcl` file. Example:

```bash
terraform init -backend-config="bucket=my-terraform-state-bucket-0707" \
  -backend-config="key=personal-terraform-tut/terraform.tfstate" \
  -backend-config="region=us-east-1" \
  -backend-config="dynamodb_table=terraform-locks-0707" \
  -backend-config="encrypt=true"
```

What happens during `terraform init` with S3 backend
1. Terraform validates the backend configuration and sets up the S3 provider for state operations.
2. If state already exists locally and the remote backend is new, Terraform will offer to copy local state to the remote backend.
3. The S3 backend will write `terraform.tfstate` objects to the specified `bucket` at `key`.
4. Terraform will use the DynamoDB table for acquiring locks when running `apply` or `plan` (if DynamoDB locking is configured).

Important backend concerns
- Object lock: If you want immutability for state objects, enable S3 Object Lock with governance or compliance mode. Note: Object Lock must be enabled at bucket creation time.
- KMS: Use an AWS KMS key for server-side encryption with a key policy that allows your Terraform role/CI to decrypt/encrypt.
- IAM least privilege: Terraform's service account needs permissions: `s3:GetObject`, `s3:PutObject`, `s3:ListBucket`, `dynamodb:PutItem`, `dynamodb:GetItem`, `dynamodb:DeleteItem`, etc. Limit access to the specific bucket and table.

---

**Terraform & AWS CLI commands — what they do and examples**

Below are the CLI commands you used or should know, grouped by purpose.

Core Terraform lifecycle
- `terraform init [options]`
  - Purpose: initialize the working directory, download provider plugins, and set up backends and modules.
  - Common flags:
    - `-backend-config="..."` — supply backend values at init time.
    - `-upgrade` — refresh and upgrade provider selection and update `terraform.lock.hcl`.
    - `-reconfigure` — reinitialize backend configuration and migrate state if needed.

- `terraform validate`
  - Purpose: validate configuration syntax and internal consistency without contacting providers.

- `terraform fmt`
  - Purpose: format HCL files to canonical style.

- `terraform plan -out=tfplan`
  - Purpose: create an execution plan showing what changes Terraform will make and save it to a file.

- `terraform show tfplan`
  - Purpose: inspect the saved plan in human readable form.

- `terraform apply tfplan` or `terraform apply` (interactive)
  - Purpose: apply changes to reach the desired state. If you pass a saved plan file, the apply will execute exactly those actions.

- `terraform destroy` or `terraform plan -destroy -out=destroy.tfplan` / `terraform apply destroy.tfplan`
  - Purpose: remove all resources created by the current configuration (careful in production).

- `terraform state` subcommands (list, show, rm, mv, pull, push)
  - Purpose: advanced state management, inspecting state, moving resources in state, or manual fixes.

Providers & versioning
- `terraform providers` — shows provider requirements and where they are referenced.
- `terraform init -upgrade` — updates `terraform.lock.hcl` to allow newer provider versions compatible with version constraints.

Debug & troubleshooting
- `TF_LOG=DEBUG terraform apply` — verbose logs for troubleshooting provider/API calls.

AWS CLI commands used for backend setup or inspection
- `aws s3api create-bucket --bucket <bucket> --region <region> --create-bucket-configuration LocationConstraint=<region>`
  - Creates an S3 bucket (object lock must be enabled at creation if needed).

- `aws s3api put-bucket-versioning --bucket <bucket> --versioning-configuration Status=Enabled`
  - Enables versioning on S3 bucket to retain previous state versions.

- `aws s3api put-bucket-object-lock-configuration --bucket <bucket> --object-lock-configuration ...`
  - Configure object lock (must be used immediately after bucket creation; not all accounts/regions support it).

- `aws dynamodb create-table --table-name terraform-locks --attribute-definitions AttributeName=LockID,AttributeType=S --key-schema AttributeName=LockID,KeyType=HASH --provisioned-throughput ReadCapacityUnits=1,WriteCapacityUnits=1`
  - Creates DynamoDB table for Terraform state locking.

- `aws ec2 describe-instance-type-offerings --location-type availability-zone --filters Name=instance-type,Values=t3.micro --region us-east-1`
  - Query which Availability Zones offer a particular instance type (useful when AZ has capacity constraints).

Miscellaneous useful AWS CLI commands
- `aws ec2 describe-subnets --subnet-ids <subnet-id>` — inspect subnet AZ details.
- `aws iam simulate-principal-policy` — test IAM permissions for Terraform's role.

---

**Detailed explanation of key changes we made in this repository**

- Replaced hard-coded AMI with `data "aws_ami" "amazon_linux2"` in `modules/ec2/main.tf`.
  - Why: AMI IDs are region-specific and change over time. Data lookups pick the most recent AMI and keep the module portable.

- Changed `instance_type` default to `t3.micro`.
  - Why: `t2.micro` is no longer universally available for Free Tier in all accounts/regions. `t3.micro` is commonly free-tier-eligible for newer accounts.

- Added `availability_zone` variable to `modules/vpc` and passed it from root.
  - Why: Explicitly controlling the AZ avoids accidentally selecting an AZ with no capacity for the chosen instance type.

- Added `allowed_ssh_cidr` as a `list(string)` and used it in the `security-group` module.
  - Why: Avoid accidental `0.0.0.0/0` SSH exposure; allow supplying multiple IP ranges.

- Added a root-level `tags` variable and applied tags across VPC, subnet, IGW, route table, security group, and EC2.
  - Why: tagging supports cost allocation, discovery, and automation.

---

**Security & Best Practices (critical for production)**

- Use a remote backend (S3 + DynamoDB) with encryption and IAM restricted access.
- Use least-privilege IAM credentials for Terraform operations. Prefer an AWS IAM role assumed by CI with short-lived credentials.
- Never commit AWS secrets or private keys into the repo.
- Use `sensitive = true` for variables that hold secrets.
- Integrate `tflint`, `tfsec`, or policy-as-code (OPA/Conftest) in CI to catch security issues early.
- Prefer SSM Session Manager over direct SSH; if SSH is necessary, restrict `allowed_ssh_cidr` to known addresses.

---

**Appendix — Troubleshooting common errors seen in this project**

- Error: `The specified instance type is not eligible for Free Tier` — fix: use a free-tier-eligible instance type (`t3.micro`) or change region/account.
- Error: `Unsupported: Your requested instance type is not supported in your requested Availability Zone` — fix: ensure your subnet AZ supports the instance type or pick a different AZ/subnet.
- Error: `locked provider registry.terraform.io/hashicorp/aws 6.13.0 does not match configured version ~> 5.0` — fix: run `terraform init -upgrade` to refresh `terraform.lock.hcl` or relax `versions.tf` constraints.
- Error: `Backend initialization required: please run "terraform init"` — fix: run `terraform init -reconfigure` when backend config changed.

---

**Commands Cheat Sheet (quick reference)**

- `terraform init` — initialize working directory (download providers and modules). Use `-backend-config` to pass S3/DynamoDB values. Use `-upgrade` to refresh lockfile.
- `terraform validate` — static checks for config.
- `terraform fmt` — format code.
- `terraform plan -out=tfplan` — create and save an execution plan.
- `terraform show tfplan` — inspect a saved plan.
- `terraform apply tfplan` — apply a saved plan (safe, reproducible).
- `terraform apply` — interactive apply (recalculates plan and asks for confirmation).
- `terraform destroy` — destroy resources.
- `terraform state list` / `terraform state show <addr>` — inspect state.

---

If you want, I can:
- Commit this README (I just updated it in the repo for you),
- Add a small GitHub Actions workflow to run `terraform fmt`, `validate`, and `plan` on PRs,
- Or walk through a live demo of `init`, `plan`, and `apply` with your backend values.

Tell me which follow-up you'd like and I will continue.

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