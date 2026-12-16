#!/usr/bin/env bash
# preparar-maven-nexus.sh - reforco "Maven e Nexus no pipeline" (08-cicd-pipelines/reforco-maven-nexus.md).
# Cria o projeto maven-nexus no estado inicial: o Pipeline maven-ci existe, mas o passo do Maven falha porque
# ninguem contou a ele que os artefatos estao no Nexus do laboratorio. Rodar de novo devolve o projeto a esse estado
# (apaga as execucoes, o Secret maven-settings e o Pipeline maven-ci-op).
# Uso: bash scripts/preparar-maven-nexus.sh
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_login
has_tekton || die "Pipelines Operator ausente"
NS="${1:-maven-nexus}"
case "$NS" in maven-nexus) ;; *) die "namespace invalido" ;; esac
SRC="$LAB_ROOT/apps/pipeline/maven-nexus"

# O exercicio so LE o maven-public, que aceita acesso anonimo: nenhuma credencial e usada aqui.
# A Route vem do projeto da infra; quem nao enxerga esse projeto (infra criada por outro usuario) usa o nome padrao dela.
NH="$(nexus_host || true)"; [ -n "$NH" ] || NH="nexus-$INFRA_NS.$APPS_DOMAIN"
for ext in pom jar; do
  code="$(http_code "http://$NH/repository/maven-public/org/ex288/ex288-hello/1.0/ex288-hello-1.0.$ext")"
  case "$code" in
    200) ;;
    404) die "o artefato de teste org.ex288:ex288-hello:1.0 ($ext) nao esta no maven-public do Nexus: rode bash scripts/infra-up.sh (passo 5/5), que publica o seed" ;;
    *)   die "Nexus respondeu HTTP $code em http://$NH (maven-public): ele esta no ar? confira com bash scripts/checar-infra.sh" ;;
  esac
done

new_project "$NS"
for i in $(seq 1 60); do exists "$NS" sa pipeline && break; sleep 2; done
exists "$NS" sa pipeline || die "SA pipeline ausente"

# Estado inicial de verdade: 'oc apply' sozinho nao desfaz o que foi acrescentado com 'oc edit'; por isso os objetos sao recriados.
oc delete pipelinerun --all -n "$NS" --ignore-not-found >/dev/null
oc delete pipeline/maven-ci pipeline/maven-ci-op task/mvn-package task/fetch-source secret/maven-settings configmap/hello-maven-src \
  -n "$NS" --ignore-not-found >/dev/null
oc create configmap hello-maven-src -n "$NS" --from-file="$SRC/pom.xml" --from-file="$SRC/App.java" >/dev/null
oc apply -n "$NS" -f "$SRC/maven-ci.yaml" >/dev/null

echo "Projeto $NS pronto: ConfigMap hello-maven-src, Tasks fetch-source e mvn-package, Pipeline maven-ci, PVC maven-work."
echo "Manifests iniciais: apps/pipeline/maven-nexus/maven-ci.yaml (copie antes de editar). Siga 08-cicd-pipelines/reforco-maven-nexus.md"
