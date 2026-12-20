#!/usr/bin/env bash
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require_login
GOT=0; TOT=0; TGOT=0; TTOT=0
pts() {
  local n="$1" d="$2"; shift 2
  TOT=$((TOT+n)); TTOT=$((TTOT+n))
  if ( "$@" ) >/dev/null 2>&1; then GOT=$((GOT+n)); TGOT=$((TGOT+n)); printf '   +%-2s %s\n' "$n" "$d"; else printf '   +0  %s (de %s)\n' "$d" "$n"; fi
}
task() { TGOT=0; TTOT=0; echo "T$1 - $2"; }
endtask() { echo "   => $TGOT / $TTOT"; echo; }
eq() { [ "$(val "$1" "$2" "$3" "$4")" = "$5" ]; }
dep() { val "$1" deployment "$2" "{.spec.template.spec.containers[0].$3}"; }
env_eq() { [ "$(dep "$1" "$2" "env[?(@.name==\"$3\")].value")" = "$4" ]; }
ready() { [ "$(ready_replicas "$1" "$2")" = "$3" ] && eq "$1" deployment "$2" '{.spec.replicas}' "$3"; }
source_build() {
  eq "$1" bc "$2" '{.spec.strategy.type}' Source &&
  eq "$1" bc "$2" '{.spec.source.git.uri}' "$(git_url "$3")" &&
  eq "$1" bc "$2" '{.spec.source.sourceSecret.name}' git-creds &&
  eq "$1" bc "$2" '{.spec.strategy.sourceStrategy.from.name}' nodejs:22-ubi9 &&
  build_complete "$1" "$2" && ready "$1" "$2" 1
}
npm() { eq "$1" bc "$2" '{.spec.strategy.sourceStrategy.env[?(@.name=="npm_config_registry")].value}' "$(nexus_url)/repository/npm-public/"; }
http_ok() { local h; h="$(route_host "$1" "$2")"; [ -n "$h" ] && [ "$(http_code "http://$h/")" = 200 ] && route_has "$1" "$2" "$3"; }
https_ok() { local h; h="$(route_host "$1" "$2")"; [ -n "$h" ] && [ "$(http_code "https://$h/")" = 200 ] && [[ "$(http_body "https://$h/")" == *"$3"* ]]; }
plain() { [ -z "$(route_tls "$1" "$2")" ] && http_ok "$@"; }
policy() { eq "$1" route "$2" '{.spec.tls.termination}' edge && eq "$1" route "$2" '{.spec.tls.insecureEdgeTerminationPolicy}' "$3"; }
redirect() { local h c; h="$(route_host "$1" "$2")"; c="$(http_code "http://$h/")"; [[ "$c" = 301 || "$c" = 302 || "$c" = 307 || "$c" = 308 ]]; }
allow() { policy "$1" "$2" Allow && http_ok "$@" && https_ok "$@"; }
a1() { source_build amber atlas webapp && eq amber bc atlas '{.spec.source.git.ref}' dev; }
a2() { npm amber atlas && env_eq amber atlas APP_MESSAGE atlas-c; }
a3() { plain amber atlas '"branch":"dev"' && route_has amber atlas '"message":"atlas-c"' && policy amber atlas-tls Redirect && redirect amber atlas-tls && https_ok amber atlas-tls '"message":"atlas-c"' && https_ok amber atlas-tls '"branch":"dev"'; }
b1() { eq basalt bc forge '{.spec.strategy.type}' Docker && eq basalt bc forge '{.spec.source.git.uri}' "$(git_url webapp-docker)" && eq basalt bc forge '{.spec.source.sourceSecret.name}' git-creds && eq basalt bc forge '{.spec.output.to.name}' forge:1.0 && build_complete basalt forge; }
b2() { eq basalt bc forge '{.spec.strategy.dockerStrategy.buildArgs[?(@.name=="NPM_REGISTRY")].value}' "$(nexus_url)/repository/npm-public/"; }
b3() { ready basalt forge 1 && exists basalt istag forge:1.0 && env_eq basalt forge DATA_DIR /tmp && allow basalt forge '"app":"webapp-docker"' && route_has basalt forge '"dataDir":"/tmp"' && https_ok basalt forge '"dataDir":"/tmp"'; }
c2() { npm jade mosaic && route_has jade mosaic "$(nexus_host)" /build-info; }
c3() { env_eq jade mosaic APP_MESSAGE mosaic-c && plain jade mosaic '"message":"mosaic-c"'; }
probe() {
  local p="$1" path="$2" period="$3" fail="$4"
  [ "$(dep sequoia beacon "$p.httpGet.path")" = "$path" ] &&
  [ "$(dep sequoia beacon "$p.httpGet.port")" = 8080 ] &&
  [ "$(dep sequoia beacon "$p.periodSeconds")" = "$period" ] &&
  [ "$(dep sequoia beacon "$p.timeoutSeconds")" = 2 ] &&
  [ "$(dep sequoia beacon "$p.failureThreshold")" = "$fail" ]
}
d4() { ready sequoia beacon 2 && for x in $(pod_restarts sequoia beacon); do [ "$x" = 0 ] || return 1; done && allow sequoia beacon beacon; }
cm_env() {
  local cm="$1" key="$2"
  [[ " $(dep pearl cfgapp 'envFrom[*].configMapRef.name') " == *" $cm "* ]] ||
  { [ "$(dep pearl cfgapp "env[?(@.name==\"$key\")].valueFrom.configMapKeyRef.name")" = "$cm" ] &&
    [ "$(dep pearl cfgapp "env[?(@.name==\"$key\")].valueFrom.configMapKeyRef.key")" = "$key" ]; }
}
secret_env() {
  local key="$1"
  [[ " $(dep pearl cfgapp 'envFrom[*].secretRef.name') " == *" db-access "* ]] ||
  { [ "$(dep pearl cfgapp "env[?(@.name==\"$key\")].valueFrom.secretKeyRef.name")" = db-access ] &&
    [ "$(dep pearl cfgapp "env[?(@.name==\"$key\")].valueFrom.secretKeyRef.key")" = "$key" ]; }
}
e1() { eq pearl cm settings '{.data.GREETING}' HelloC && eq pearl cm settings '{.data.LANG_CODE}' pt-BR && cm_env settings GREETING && cm_env settings LANG_CODE; }
e2() { eq pearl cm endpoint-config '{.data.API_HOST}' http://backend:8080 && cm_env endpoint-config API_HOST; }
e3() { secret_env DB_USER && secret_env DB_PASSWORD; }
e4() {
  [ "$(dep pearl cfgapp 'env[?(@.name=="POD_NAME")].valueFrom.fieldRef.fieldPath')" = metadata.name ] || return 1
  local p
  for p in $(oc get pods -n pearl -l app=cfgapp -o jsonpath='{.items[*].metadata.name}'); do
    plain pearl cfgapp "\"podName\":\"$p\"" && route_has pearl cfgapp '"greeting":"HelloC"' && route_has pearl cfgapp '"lang":"pt-BR"' && route_has pearl cfgapp '"apiHost":"http://backend:8080"' && route_has pearl cfgapp '"dbUser":"svc-c"' && route_has pearl cfgapp '"hasPassword":true' && return 0
  done
  return 1
}
f1() { exists topaz template deploy-c && eq topaz template build-c '{.parameters[?(@.name=="NPM_REGISTRY")].name}' NPM_REGISTRY; }
f2() { source_build topaz prism webapp && eq topaz bc prism '{.spec.source.git.ref}' dev && npm topaz prism; }
f3() { env_eq topaz prism APP_MESSAGE prism-c && plain topaz prism '"branch":"dev"' && route_has topaz prism '"message":"prism-c"'; }
helm_hist() { helm history "$2" -n "$1" -o json; }
helm_state() {
  local ns="$1" name="$2" stage="$3" message="$4"
  ready "$ns" "$name" 1 && eq "$ns" deployment "$name" '{.metadata.labels.stage}' "$stage" &&
  eq "$ns" deployment "$name" '{.spec.template.metadata.labels.stage}' "$stage" &&
  [ "$(oc get pods -n "$ns" -l "app.kubernetes.io/instance=$name,stage=$stage" --no-headers 2>/dev/null | wc -l)" -ge 1 ] &&
  http_ok "$ns" "$name" "$message" &&
  helm_hist "$ns" "$name" | python3 -c 'import json,sys; h=json.load(sys.stdin); assert h[-1]["chart"]=="customer-c-0.1.0" and h[-1]["status"]=="deployed"'
}
g2() {
  helm_hist lotus-prod customer-prod | python3 -c 'import json,sys; h=json.load(sys.stdin); assert len(h)>=3 and h[0]["chart"]=="customer-c-0.1.0" and any(x["chart"]=="customer-c-0.2.0" for x in h[1:-1]) and h[-1]["chart"]=="customer-c-0.1.0" and h[-1]["status"]=="deployed" and "rollback to 1" in h[-1]["description"].lower()' &&
  helm get values customer-prod -n lotus-prod --revision 2 -o json | python3 -c 'import sys,json; v=json.load(sys.stdin); assert v["replicaCount"]==2 and v["customLabels"]["stage"]=="prod" and v["message"]=="lotus-prod"'
}
echo "=== Simulado C ==="
task 1 Git; pts 12 "Git privado, branch dev, build e deploy" a1; pts 12 "Nexus e runtime" a2; pts 12 "HTTP e Redirect" a3; endtask
task 2 Dockerfile; pts 12 "Build Docker e tag" b1; pts 12 "ARG Nexus" b2; pts 12 "Deploy e HTTP/HTTPS Allow" b3; endtask
task 3 S2I; pts 12 "Build Source e deploy" source_build jade mosaic webapp-s2i; pts 12 "Nexus e build-info" c2; pts 12 "Runtime e Route" c3; endtask
task 4 Probes; pts 9 "Startup" probe startupProbe /healthz 5 12; pts 9 "Readiness" probe readinessProbe /ready 4 3; pts 9 "Liveness" probe livenessProbe /healthz 10 3; pts 9 "2 replicas e HTTP/HTTPS" d4; endtask
task 5 Configuracao; pts 9 "ConfigMap literal" e1; pts 9 "ConfigMap arquivo" e2; pts 9 "Secret existente" e3; pts 9 "Downward API e resposta HTTP" e4; endtask
task 6 Templates; pts 12 "Templates registrados e parametro" f1; pts 12 "Build" f2; pts 12 "Deploy e Route" f3; endtask
task 7 Helm; pts 12 "Release dev" helm_state lotus-dev customer-dev dev lotus-dev; pts 12 "Upgrade e rollback comprovados" g2; pts 12 "Release prod final" helm_state lotus-prod customer-prod prod lotus-prod; endtask
task 8 Tekton
out="$(bash "$LAB_ROOT/scripts/validar-tekton-reforco.sh" phoenix 2>&1)" || true
printf '%s\n' "$out"
npass="$(printf '%s\n' "$out" | grep -c '^PASS ' || true)"
npass=$((npass>11?11:npass))
TGOT=$((npass*48/11)); TTOT=48; GOT=$((GOT+TGOT)); TOT=$((TOT+TTOT)); endtask
echo "TOTAL: $GOT / $TOT"
if [ "$TOT" -gt 0 ] && [ "$((GOT * 100 / TOT))" -ge 70 ]; then
  echo "Resultado do simulado: APROVADO (referencia de 70%)"
else
  echo "Resultado do simulado: REPROVADO (referencia de 70%)"
fi
# Nota baixa nao e erro de execucao do corretor.
exit 0
