#!/usr/bin/env bash
# limpar-maven-nexus.sh - remove o projeto do reforco "Maven e Nexus no pipeline". Nao toca na infra.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_login
delete_projects maven-nexus
