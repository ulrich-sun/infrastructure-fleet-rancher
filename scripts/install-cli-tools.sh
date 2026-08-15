#!/bin/bash
# Installe kubectl, kubectx/kubens, k9s, awscli v2 et l'auto-complétion bash
# sur une machine Ubuntu (amd64). Identique au user_data du module
# modules/compute/ec2-instance, réutilisable en standalone.
#
# Usage : sudo scripts/install-cli-tools.sh
set -euxo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Ce script doit être exécuté en root (sudo scripts/install-cli-tools.sh)." >&2
  exit 1
fi

TARGET_USER="${SUDO_USER:-ubuntu}"
TARGET_HOME="$(getent passwd "${TARGET_USER}" | cut -d: -f6)"

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y unzip git jq tar gzip curl bash-completion

# --- AWS CLI v2 ---
curl -sSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
unzip -q /tmp/awscliv2.zip -d /tmp
/tmp/aws/install --update
rm -rf /tmp/awscliv2.zip /tmp/aws

# --- kubectl ---
KUBECTL_VERSION="$(curl -sL https://dl.k8s.io/release/stable.txt)"
curl -sSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl" -o /usr/local/bin/kubectl
chmod +x /usr/local/bin/kubectl

# --- kubectx / kubens ---
rm -rf /opt/kubectx
git clone --depth 1 https://github.com/ahmetb/kubectx /opt/kubectx
ln -sf /opt/kubectx/kubectx /usr/local/bin/kubectx
ln -sf /opt/kubectx/kubens /usr/local/bin/kubens

# --- k9s ---
K9S_VERSION="$(curl -sL https://api.github.com/repos/derailed/k9s/releases/latest | jq -r .tag_name)"
curl -sSL "https://github.com/derailed/k9s/releases/download/${K9S_VERSION}/k9s_Linux_amd64.tar.gz" -o /tmp/k9s.tar.gz
tar -xzf /tmp/k9s.tar.gz -C /tmp k9s
install -m 0755 /tmp/k9s /usr/local/bin/k9s
rm -f /tmp/k9s.tar.gz

# --- Auto-complétion bash ---
kubectl completion bash > /etc/bash_completion.d/kubectl
cp /opt/kubectx/completion/kubectx.bash /etc/bash_completion.d/kubectx
cp /opt/kubectx/completion/kubens.bash /etc/bash_completion.d/kubens

AWS_COMPLETER="$(command -v aws_completer || true)"
if [ -n "${AWS_COMPLETER}" ]; then
  echo "complete -C '${AWS_COMPLETER}' aws" > /etc/profile.d/aws-cli-completion.sh
fi

if [ -n "${TARGET_HOME}" ] && [ -w "${TARGET_HOME}" ]; then
  cat <<'EOF' >> "${TARGET_HOME}/.bashrc"

# Ajouts install-cli-tools.sh
source /etc/bash_completion.d/kubectl
alias k=kubectl
complete -F __start_kubectl k
EOF
  chown "${TARGET_USER}:${TARGET_USER}" "${TARGET_HOME}/.bashrc"
fi

echo "Installation terminée : $(kubectl version --client --short 2>/dev/null || true), $(k9s version --short 2>/dev/null || true), $(aws --version)"
