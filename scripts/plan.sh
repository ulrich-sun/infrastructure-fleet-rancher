#!/usr/bin/env bash
# Usage: scripts/plan.sh
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
terraform init -upgrade
terraform plan
