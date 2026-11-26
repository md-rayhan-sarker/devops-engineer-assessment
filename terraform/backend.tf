# Replace example bucket/key in the actual project. Create the bucket first.
terraform {
  backend "s3" {
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true
  }
}
