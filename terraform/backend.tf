# Replace example bucket/key in the actual project. Create the bucket first.
terraform {
  backend "s3" {
    bucket       = "CHANGE_ME_DEVOPS_ASSESSMENT_TFSTATE"
    key          = "devops-task/terraform.tfstate"
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true
  }
}
