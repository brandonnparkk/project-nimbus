terraform {
  backend "s3" {
    bucket       = "project-nimbus-monitoring"
    key          = "env/dev/terraform.tfstate"
    region       = "us-west-2"
    encrypt      = true
    use_lockfile = true
  }
}