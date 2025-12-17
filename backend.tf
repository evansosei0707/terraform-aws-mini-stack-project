/*
  S3 backend template.
  Do NOT commit real credentials or KMS ARNs into the repo.

  To initialize with this backend provide backend config values at init time:
  terraform init \
    -backend-config="bucket=YOUR_BUCKET_NAME" \
    -backend-config="key=personal-terraform-tut/terraform.tfstate" \
    -backend-config="region=us-east-1" \
    -backend-config="dynamodb_table=YOUR_DYNAMODB_LOCK_TABLE" \
    -backend-config="encrypt=true"

  If you want object lock enabled you'll need to create the S3 bucket with
  object lock enabled at creation time (this is done outside Terraform).
*/

terraform {
  backend "s3" {
    # Example placeholders - replace at init time or edit carefully
    bucket         = "my-terraform-state-bucket-0707"
    key            = "personal-terraform-tut/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "dynamodb_table=terraform-locks-0707"
    encrypt        = true
  }
}
