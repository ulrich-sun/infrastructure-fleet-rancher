locals {
  aws_region  = get_env("AWS_REGION", "us-west-2")
  aws_profile = get_env("AWS_PROFILE", "")

  common_tags = {
    Project   = "five-k3s-clusters"
    ManagedBy = "Terragrunt"
  }
}

remote_state {
  backend = "s3"

  generate = {
    path      = "backend.tf"
    if_exists = "overwrite_terragrunt"
  }

  config = {
    bucket       = get_env("TF_STATE_BUCKET")
    key          = "${path_relative_to_include()}/terraform.tfstate"
    region       = local.aws_region
    encrypt      = true
    use_lockfile = true
  }
}

generate "provider" {
  path      = "provider.tf"
  if_exists = "overwrite_terragrunt"

  contents = <<-EOF
    provider "aws" {
      region  = "${local.aws_region}"
      profile = ${local.aws_profile != "" ? jsonencode(local.aws_profile) : "null"}

      default_tags {
        tags = ${jsonencode(local.common_tags)}
      }
    }
  EOF
}
