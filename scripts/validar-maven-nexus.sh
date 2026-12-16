#!/usr/bin/env bash
# validar-maven-nexus.sh - corrige o reforco "Maven e Nexus no pipeline" (08-cicd-pipelines/reforco-maven-nexus.md).
# Olha so o estado do cluster: tanto faz ter iniciado as execucoes com tkn ou com YAML.
# Uso: bash scripts/validar-maven-nexus.sh
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_login
NS="${1:-maven-nexus}"
case "$NS" in maven-nexus) ;; *) die "namespace invalido" ;; esac
SRC="$LAB_ROOT/apps/pipeline/maven-nexus"
# Download da dependencia que so existe no Nexus (aceita a URL do Service ou a da Route); $1 = id do espelho (regex).
dep_line() { printf 'Downloaded from %s: http://[^ ]+/repository/maven-public/org/ex288/ex288-hello/1\\.0/ex288-hello-1\\.0\\.jar' "$1"; }

has_word() { [[ " $1 " == *" $2 "* ]]; }                                         # <lista separada por espaco> <palavra>
runs() { oc get pipelinerun -n "$NS" -l "tekton.dev/pipeline=$1" -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}' 2>/dev/null; }
run_ok() { [ "$(val "$NS" pipelinerun "$1" '{.status.conditions[?(@.type=="Succeeded")].status}')" = True ]; }
build_log() { oc logs -n "$NS" -l "tekton.dev/pipelineRun=$1,tekton.dev/pipelineTask=build" --all-containers --tail=-1 2>/dev/null; }
from_nexus() {  # <pipelinerun> <id do espelho (regex)>: a dependencia veio do Nexus e o build terminou bem
  local log; log="$(build_log "$1")"
  grep -Eq "$(dep_line "$2")" <<< "$log" && grep -Fq 'BUILD SUCCESS' <<< "$log"
}

settings_secret() {  # o conteudo do Secret e lido aqui dentro e nunca e impresso
  secret_val "$NS" maven-settings 'settings\.xml' | tr -d ' \t\r\n' | grep -Eq '<mirror>.*<url>http://[^<]+/repository/maven-public/?</url>'
}
task_ws() {
  has_word "$(val "$NS" task mvn-package '{.spec.workspaces[*].name}')" maven_config &&
  [[ "$(val "$NS" task mvn-package '{.spec.steps[*].script}')" == *'workspaces.maven_config.path'* ]]
}
pipeline_ws() {
  has_word "$(val "$NS" pipeline maven-ci '{.spec.workspaces[*].name}')" maven_config &&
  [ "$(val "$NS" pipeline maven-ci '{.spec.tasks[?(@.name=="build")].taskRef.name}')" = mvn-package ] &&
  [ "$(val "$NS" pipeline maven-ci '{.spec.tasks[?(@.name=="build")].workspaces[?(@.name=="maven_config")].workspace}')" = maven_config ]
}
e1_run() {
  local r
  for r in $(runs maven-ci); do
    run_ok "$r" || continue
    [ "$(val "$NS" pipelinerun "$r" '{.spec.workspaces[?(@.name=="maven_config")].secret.secretName}')" = maven-settings ] || continue
    from_nexus "$r" '[^ ]+' && return 0
  done
  return 1
}
op_task() {
  local t='{.spec.tasks[?(@.name=="build")]'
  [ "$(val "$NS" pipeline maven-ci-op "$t.taskRef.resolver}")" = cluster ] &&
  [ "$(val "$NS" pipeline maven-ci-op "$t.taskRef.params[?(@.name==\"name\")].value}")" = maven ] &&
  [ "$(val "$NS" pipeline maven-ci-op "$t.taskRef.params[?(@.name==\"namespace\")].value}")" = openshift-pipelines ] &&
  [ -n "$(val "$NS" pipeline maven-ci-op "$t.params[?(@.name==\"MAVEN_MIRROR_URL\")].value}")" ] &&
  [ -z "$(val "$NS" pipeline maven-ci-op "$t.workspaces[?(@.name==\"maven_settings\")].workspace}")" ]
}
e2_run() {  # 'mirror.default' e o id do espelho que a Task maven do Operator gera a partir de MAVEN_MIRROR_URL
  local r
  for r in $(runs maven-ci-op); do
    run_ok "$r" && from_nexus "$r" 'mirror\.default' && return 0
  done
  return 1
}
cm_same() { [ "$(val "$NS" configmap hello-maven-src "{.data.$1}")" = "$(cat "$SRC/$2")" ]; }   # <chave no jsonpath> <arquivo original>
src_intact() { cm_same 'pom\.xml' pom.xml && cm_same 'App\.java' App.java; }

test_task 'E1 Secret maven-settings: chave settings.xml com um <mirror> para o maven-public do Nexus' settings_secret
test_task 'E1 Task mvn-package declara o workspace maven_config e usa o caminho dele no passo' task_ws
test_task 'E1 Pipeline maven-ci declara o workspace maven_config e repassa a tarefa build' pipeline_ws
test_task 'E1 PipelineRun do maven-ci Succeeded: Secret no workspace e dependencia baixada do Nexus' e1_run
test_task 'E2 Pipeline maven-ci-op: Task maven do Operator (cluster resolver) com MAVEN_MIRROR_URL, sem settings.xml' op_task
test_task 'E2 PipelineRun do maven-ci-op Succeeded: dependencia baixada do Nexus pelo espelho gerado' e2_run
test_task 'Projeto Maven intacto: ConfigMap hello-maven-src igual ao original (pom.xml e App.java)' src_intact
complete_validation 'T8 reforco Maven e Nexus'
