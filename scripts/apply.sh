#!/usr/bin/env bash
# Usage: scripts/apply.sh
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
terraform init -upgrade
terraform apply
