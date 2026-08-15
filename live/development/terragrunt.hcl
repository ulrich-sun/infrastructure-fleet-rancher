include "root" {
  path = find_in_parent_folders("root.hcl")
}

terraform {
  source = "../../modules/k3s-clusters"
}

inputs = {
  environment         = "development"
  cluster_count       = 5
  instance_type       = "t3.medium"
  root_volume_size    = 30
  ssh_key_name        = "development-k3s-terraform"
  k3s_version         = ""
  admin_cidr          = "142.118.116.95/32"
  artifacts_directory = "${get_terragrunt_dir()}/generated"
}
