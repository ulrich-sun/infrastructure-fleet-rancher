locals {
  clusters = {
    for index in range(var.cluster_count) :
    format("k3s-cluster-%02d", index + 1) => index
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_ssm_parameter" "ubuntu_ami" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

resource "aws_vpc" "k3s" {
  cidr_block           = "10.80.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "k3s-vpc" }
}

resource "aws_internet_gateway" "k3s" {
  vpc_id = aws_vpc.k3s.id
  tags   = { Name = "k3s-internet-gateway" }
}

resource "aws_subnet" "public" {
  for_each = local.clusters

  vpc_id                  = aws_vpc.k3s.id
  cidr_block              = cidrsubnet(aws_vpc.k3s.cidr_block, 8, each.value)
  availability_zone       = data.aws_availability_zones.available.names[each.value % length(data.aws_availability_zones.available.names)]
  map_public_ip_on_launch = true

  tags = {
    Name    = "${each.key}-subnet"
    Cluster = each.key
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.k3s.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.k3s.id
  }

  tags = { Name = "k3s-public-route-table" }
}

resource "aws_route_table_association" "public" {
  for_each       = aws_subnet.public
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "k3s" {
  name        = "k3s-admin-access"
  description = "SSH et API Kubernetes depuis le laptop administrateur"
  vpc_id      = aws_vpc.k3s.id

  ingress {
    description = "SSH depuis le laptop"
    protocol    = "tcp"
    from_port   = 22
    to_port     = 22
    cidr_blocks = [var.admin_cidr]
  }

  ingress {
    description = "API Kubernetes depuis le laptop"
    protocol    = "tcp"
    from_port   = 6443
    to_port     = 6443
    cidr_blocks = [var.admin_cidr]
  }

  ingress {
    description = "Communication interne des noeuds"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    self        = true
  }

  egress {
    description = "Acces sortant"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "random_password" "cluster_token" {
  for_each = local.clusters
  length   = 48
  special  = false
}

resource "tls_private_key" "k3s" {
  algorithm = "ED25519"
}

resource "aws_key_pair" "k3s" {
  key_name   = var.ssh_key_name
  public_key = tls_private_key.k3s.public_key_openssh

  tags = {
    Name = var.ssh_key_name
  }
}

resource "local_sensitive_file" "ssh_private_key" {
  filename        = "${var.artifacts_directory}/${var.ssh_key_name}.pem"
  content         = tls_private_key.k3s.private_key_openssh
  file_permission = "0600"
}

resource "local_file" "ssh_public_key" {
  filename        = "${var.artifacts_directory}/${var.ssh_key_name}.pub"
  content         = tls_private_key.k3s.public_key_openssh
  file_permission = "0644"
}

resource "aws_eip" "k3s" {
  for_each = local.clusters
  domain   = "vpc"

  tags = {
    Name    = "${each.key}-public-ip"
    Cluster = each.key
  }
}

resource "aws_instance" "k3s" {
  for_each = local.clusters

  ami                    = data.aws_ssm_parameter.ubuntu_ami.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public[each.key].id
  vpc_security_group_ids = [aws_security_group.k3s.id]
  key_name               = aws_key_pair.k3s.key_name

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true
  }

  user_data_replace_on_change = true
  user_data                   = <<-USERDATA
    #!/bin/bash
    set -euxo pipefail
    apt-get update
    apt-get install -y curl

    K3S_VERSION="${var.k3s_version}"
    if [ -n "$K3S_VERSION" ]; then
      export INSTALL_K3S_VERSION="$K3S_VERSION"
    fi

    curl -sfL https://get.k3s.io | \
      K3S_TOKEN="${random_password.cluster_token[each.key].result}" \
      INSTALL_K3S_EXEC="server --node-name=${each.key} --tls-san=${aws_eip.k3s[each.key].public_ip} --write-kubeconfig-mode=600" \
      sh -
  USERDATA

  depends_on = [aws_route_table_association.public]

  tags = {
    Name    = each.key
    Cluster = each.key
    Role    = "k3s-server"
  }
}

resource "aws_eip_association" "k3s" {
  for_each      = local.clusters
  allocation_id = aws_eip.k3s[each.key].id
  instance_id   = aws_instance.k3s[each.key].id
}

resource "local_sensitive_file" "fetch_kubeconfigs" {
  filename        = "${var.artifacts_directory}/fetch-kubeconfigs.ps1"
  file_permission = "0600"

  content = <<-POWERSHELL
    $ErrorActionPreference = "Stop"
    $KeyPath = Join-Path $PSScriptRoot "${var.ssh_key_name}.pem"
    $OutputDirectory = Join-Path $PSScriptRoot "kubeconfigs"
    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null

    $Clusters = @{
    %{for name, eip in aws_eip.k3s~}
      "${name}" = "${eip.public_ip}"
    %{endfor~}
    }

    foreach ($Cluster in $Clusters.GetEnumerator()) {
      $Name = $Cluster.Key
      $Address = $Cluster.Value
      $Destination = Join-Path $OutputDirectory "$Name.yaml"
      $Config = ssh -o StrictHostKeyChecking=accept-new -i $KeyPath "ubuntu@$Address" "sudo cat /etc/rancher/k3s/k3s.yaml"
      if ($LASTEXITCODE -ne 0) { throw "Echec pour $Name" }
      $Config = $Config.Replace("https://127.0.0.1:6443", "https://$Address`:6443")
      $Config = $Config.Replace("default", $Name)
      [System.IO.File]::WriteAllText($Destination, $Config, [System.Text.UTF8Encoding]::new($false))
      Write-Host "Cree : $Destination"
    }
  POWERSHELL

  depends_on = [aws_eip_association.k3s]
}
