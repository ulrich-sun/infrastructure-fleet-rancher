output "cluster_public_ips" {
  value = { for name, eip in aws_eip.k3s : name => eip.public_ip }
}

output "kubernetes_api_endpoints" {
  value = { for name, eip in aws_eip.k3s : name => "https://${eip.public_ip}:6443" }
}

output "ssh_private_key_path" {
  description = "Chemin de la cle privee SSH generee."
  value       = local_sensitive_file.ssh_private_key.filename
}

output "ssh_commands" {
  value = {
    for name, eip in aws_eip.k3s :
    name => "ssh -i \"${local_sensitive_file.ssh_private_key.filename}\" ubuntu@${eip.public_ip}"
  }
}

output "instructions" {
  value = <<-EOT
    Recuperer les kubeconfigs :
      & "${local_sensitive_file.fetch_kubeconfigs.filename}"

    Utiliser le premier cluster :
      $env:KUBECONFIG = "${var.artifacts_directory}\kubeconfigs\k3s-cluster-01.yaml"
      kubectl get nodes
  EOT
}
