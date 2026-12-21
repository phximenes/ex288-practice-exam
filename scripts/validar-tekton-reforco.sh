#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_login
NS="${1:-tekton-reforco}"
case "$NS" in tekton-reforco|phoenix) ;; *) die "namespace invalido" ;; esac
MAVEN=http://nexus.ex288-v3-infra.svc:8081/repository/maven-public/
run_ok() { [ "$(val "$NS" pipelinerun "$1" '{.status.conditions[?(@.type=="Succeeded")].status}')" = True ]; }
run_param() { [ "$(val "$NS" pipelinerun "$1" '{.spec.params[?(@.name=="maven-url")].value}')" = "$MAVEN" ]; }
# Le o log inteiro antes de procurar. Com pipefail, "oc logs | grep -q" da falso FAIL em log longo:
# o grep sai no primeiro acerto, o oc logs recebe SIGPIPE (141) e o pipe inteiro conta como erro.
log_has() {
  local out
  out="$(oc logs -n "$NS" -l "tekton.dev/pipelineRun=$1,tekton.dev/pipelineTask=$2" -c "step-$3" --tail=-1)" || return 1
  grep -Fq -- "$4" <<< "$out"
}
maven_ok() { log_has "$1" maven-build package "$MAVEN"; }
artifact_ok() { log_has "$1" validate check ARTIFACT_OK; }
trigger_run() {
  local r
  while read -r r; do
    [[ "$r" == java-trigger-* ]] || continue
    run_ok "$r" && run_param "$r" && maven_ok "$r" && artifact_ok "$r" && return 0
  done < <(oc get pipelinerun -n "$NS" -l ex288-trigger=java -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')
  return 1
}
param_declared() { [ "$(val "$NS" pipeline java-pipeline '{.spec.params[?(@.name=="maven-url")].type}')" = string ]; }
route_ok() { [ "$(val "$NS" route java-listener '{.spec.to.name}')" = el-java-listener ] && [ "$(val "$NS" route java-listener '{.status.ingress[0].conditions[?(@.type=="Admitted")].status}')" = True ]; }
test_task 'Pipeline declara maven-url string' param_declared
test_task 'PipelineRun manual informa URL interna' run_param java-build
test_task 'PipelineRun manual Succeeded' run_ok java-build
test_task 'Maven acessou Nexus (log)' maven_ok java-build
test_task 'JAR validado (log)' artifact_ok java-build
for pair in 'eventlistener java-listener' 'trigger java-trigger' 'triggerbinding java-binding' 'triggertemplate java-template'; do
  read -r kind name <<< "$pair"
  test_task "$kind $name" exists "$NS" "$kind" "$name"
done
test_task 'Route java-listener admitida' route_ok
test_task 'PipelineRun de Trigger Succeeded com Maven e JAR' trigger_run
complete_validation 'T8 reforco Tekton'
