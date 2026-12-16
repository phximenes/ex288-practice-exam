[← enunciado](reforco-maven-nexus.md) | [T8](README.md) | [índice](../README.md)

# T8 — Reforço: Maven e Nexus no pipeline — solução

**Status: VALIDADO NO CLUSTER em 2026-12-16** (OpenShift 5.0.0, Pipelines Operator 1.24.4, `tkn` 0.42.0, como `developer`). Ciclo executado: `preparar-maven-nexus.sh` → validador com `1 PASS / 6 FAIL` → os blocos `bash` abaixo, extraídos deste arquivo e executados sem alteração → validador com `7 PASS / 0 FAIL`. O item que já passa no início é o que confere se o projeto Maven continua intacto; ele falha se o `pom.xml` do ConfigMap for alterado (testado). O `developer` usado no teste não enxerga o projeto da infra, então o preparo chegou ao Nexus pelo nome padrão da Route. Não executado: o preparo com o Nexus fora do ar ou sem o artefato de teste (as duas mensagens de erro do script).

Os comandos usam `-n maven-nexus` em vez de `oc project`, para não trocar o projeto corrente do seu terminal.

## A resposta curta

O Maven não é apontado para o Nexus pelo `pom.xml`. Quem diz ao Maven de onde baixar é o **`settings.xml`** (bloco `<mirror>`), e ele precisa chegar ao passo do pipeline que roda o `mvn`. Conforme quem roda o `mvn`, o lugar muda:

| Quem roda o `mvn` | Onde configurar | Situação neste lab |
| --- | --- | --- |
| Task própria com `mvn` no `script` | `settings.xml` em Secret ou ConfigMap, entregue por um workspace, e `mvn -s CAMINHO/settings.xml` | `VERIFICADO` (E1) |
| Task `maven` do Operator | parâmetro `MAVEN_MIRROR_URL` | `VERIFICADO` (E2) |
| Task `maven` do Operator | workspace opcional `maven_settings` com o seu `settings.xml` | `VERIFICADO` (variação) |
| Build S2I Java (BuildConfig) | variável de **build** `MAVEN_MIRROR_URL` (`oc set env bc/NOME ...` ou `--build-env`) | `NÃO VERIFICADO` aqui; é o que o curso usa no capítulo de builds |

Alterar o `pom.xml` exigiria commit e push no repositório da aplicação e mudaria o projeto, não o pipeline. Além disso, `<repositories>` no `pom.xml` não vale para os plugins do Maven, que precisam de `<pluginRepositories>`.

## E1 — `settings.xml` em um workspace

### Ver a falha

```bash
N=maven-nexus
mkdir -p ~/maven-nexus && cd ~/maven-nexus
tkn pipeline start maven-ci -n "$N" -w name=shared,claimName=maven-work --showlog
oc get pipelinerun -n "$N"
```

O fim do log, medido no cluster:

```text
[build : build] [INFO] Downloading from central: https://repo1.maven.org/maven2/org/ex288/ex288-hello/1.0/ex288-hello-1.0.jar
[build : build] [INFO] BUILD FAILURE
[build : build] [ERROR] Failed to execute goal on project hello-maven: Could not resolve dependencies for project org.ex288:hello-maven:jar:1.0
[build : build] [ERROR] dependency: org.ex288:ex288-hello:jar:1.0 (compile)
[build : build] [ERROR] 	Could not find artifact org.ex288:ex288-hello:jar:1.0 in central (https://repo1.maven.org/maven2)
```

O que ler: **`Downloading from central: https://repo1.maven.org/...`**. O Maven foi ao repositório central, não ao Nexus. Nenhum espelho está em uso.

### O `settings.xml` e o Secret

```bash
cat > settings.xml <<'EOF'
<settings>
  <mirrors>
    <mirror>
      <id>nexus</id>
      <mirrorOf>*</mirrorOf>
      <url>http://nexus.ex288-v3-infra.svc:8081/repository/maven-public/</url>
    </mirror>
  </mirrors>
</settings>
EOF
oc create secret generic maven-settings -n "$N" --from-file=settings.xml
```

`<mirrorOf>*</mirrorOf>` manda **todos** os repositórios para o Nexus, inclusive o de plugins. O `<id>` é livre e aparece no log (`Downloaded from nexus: ...`). O nome da chave do Secret vem do nome do arquivo: `settings.xml`.

### A Task e o Pipeline

Três lugares precisam do workspace: a Task (declara e usa), o Pipeline (declara e repassa) e a execução (liga ao Secret).

```bash
cat <<'EOF' | oc apply -n "$N" -f -
apiVersion: tekton.dev/v1
kind: Task
metadata:
  name: mvn-package
spec:
  workspaces:
    - name: source
    - name: maven_config
  params:
    - name: app_path
      type: string
      default: app
  steps:
    - name: build
      image: registry.access.redhat.com/ubi9/openjdk-17:latest
      workingDir: $(workspaces.source.path)/$(params.app_path)
      script: |
        #!/bin/sh
        set -eu
        mvn -B -s "$(workspaces.maven_config.path)/settings.xml" clean package
        ls -l target/*.jar
---
apiVersion: tekton.dev/v1
kind: Pipeline
metadata:
  name: maven-ci
spec:
  workspaces:
    - name: shared
    - name: maven_config
  tasks:
    - name: fetch
      taskRef:
        name: fetch-source
      workspaces:
        - name: output
          workspace: shared
    - name: build
      runAfter:
        - fetch
      taskRef:
        name: mvn-package
      workspaces:
        - name: source
          workspace: shared
        - name: maven_config
          workspace: maven_config
EOF
```

### Executar

```bash
tkn pipeline start maven-ci -n "$N" \
  -w name=shared,claimName=maven-work \
  -w name=maven_config,secret=maven-settings \
  --showlog
tkn pipelinerun describe --last -n "$N" | head -12
```

O log passa a mostrar `Downloaded from nexus: http://nexus.ex288-v3-infra.svc:8081/repository/maven-public/org/ex288/ex288-hello/1.0/ex288-hello-1.0.jar` e termina em `BUILD SUCCESS`. No meio do log aparecem avisos `Checksum validation failed, no checksums available` sobre o `ex288-hello`, cada um seguido de um rastro de pilha Java longo. Não são erros: o Nexus do lab não serve os arquivos `.sha1` do artefato de teste (HTTP 404). O que decide é o `BUILD SUCCESS` no fim.

Sem o `tkn`, a mesma execução em YAML:

```bash
RUN="$(oc create -n "$N" -o name -f - <<'EOF'
apiVersion: tekton.dev/v1
kind: PipelineRun
metadata:
  generateName: maven-ci-run-
spec:
  pipelineRef:
    name: maven-ci
  workspaces:
    - name: shared
      persistentVolumeClaim:
        claimName: maven-work
    - name: maven_config
      secret:
        secretName: maven-settings
EOF
)"
echo "$RUN"
oc wait "$RUN" -n "$N" --for=condition=Succeeded --timeout=300s
oc logs -n "$N" -l "tekton.dev/pipelineRun=${RUN##*/},tekton.dev/pipelineTask=build" --all-containers --tail=3
```

O `oc wait` recebe o nome da execução criada. Com um seletor (`-l tekton.dev/pipeline=maven-ci`) ele esperaria também a execução que falhou no início e só terminaria no fim do tempo limite.

## E2 — Task `maven` do Operator

### Descobrir parâmetros e workspaces

```bash
oc get task maven -n openshift-pipelines \
  -o jsonpath='{range .spec.params[*]}{.name}{"\t"}{.description}{"\n"}{end}{range .spec.workspaces[*]}{"workspace: "}{.name}{"\toptional="}{.optional}{"\n"}{end}'
```

Saída medida (Pipelines 1.24.4): parâmetros `GOALS`, `MAVEN_MIRROR_URL`, `JAVA_VERSION`, `SUBDIRECTORY` e `ENV_VARS`; workspaces `source` (obrigatório) e `server_secret`, `proxy_secret`, `proxy_configmap` e `maven_settings` (opcionais). Com o `tkn`: `tkn task describe maven -n openshift-pipelines`.

### O Pipeline e a execução

```bash
cat <<'EOF' | oc apply -n "$N" -f -
apiVersion: tekton.dev/v1
kind: Pipeline
metadata:
  name: maven-ci-op
spec:
  params:
    - name: MAVEN_MIRROR_URL
      type: string
  workspaces:
    - name: shared
  tasks:
    - name: fetch
      taskRef:
        name: fetch-source
      workspaces:
        - name: output
          workspace: shared
    - name: build
      runAfter:
        - fetch
      taskRef:
        resolver: cluster
        params:
          - name: kind
            value: task
          - name: name
            value: maven
          - name: namespace
            value: openshift-pipelines
      params:
        - name: MAVEN_MIRROR_URL
          value: $(params.MAVEN_MIRROR_URL)
        - name: SUBDIRECTORY
          value: app
        - name: GOALS
          value:
            - -B
            - clean
            - package
      workspaces:
        - name: source
          workspace: shared
EOF
tkn pipeline start maven-ci-op -n "$N" \
  -p MAVEN_MIRROR_URL=http://nexus.ex288-v3-infra.svc:8081/repository/maven-public/ \
  -w name=shared,claimName=maven-work \
  --showlog
```

A Task gera o `settings.xml` sozinha (passo `maven-generate`) e roda `mvn -s maven-generate/settings.xml` (passo `maven-goals`). O espelho gerado tem o id `mirror.default`, então o log mostra `Downloaded from mirror.default: http://nexus.ex288-v3-infra.svc:8081/...`.

### Conferir

Na raiz do repositório: `bash scripts/validar-maven-nexus.sh` (esperado: `7 PASS / 0 FAIL`).

## Variações e armadilhas (medidas no cluster em 2026-12-16)

| Situação | O que acontece | Como resolver |
| --- | --- | --- |
| O Pipeline declara `maven_config` e a execução não liga o workspace | A execução nem começa: `InvalidWorkspaceBindings`, "pipeline requires workspace with name "maven_config" be provided by pipelinerun" | `-w name=maven_config,secret=maven-settings` no `tkn`, ou o item em `spec.workspaces` do PipelineRun |
| O `settings.xml` está em ConfigMap, não em Secret | Funciona do mesmo jeito (o validador deste exercício pede Secret) | `-w name=maven_config,config=NOME` no `tkn`; `configMap: {name: NOME}` no PipelineRun |
| Definir só a variável de ambiente `MAVEN_MIRROR_URL` no passo de uma Task própria (imagem `ubi9/openjdk-17`) | Não tem efeito: o `mvn` continua baixando do repositório central | Use `mvn -s`. Na Task `maven` do Operator, `MAVEN_MIRROR_URL` é um **parâmetro** da Task, não uma variável solta |
| Task `maven` do Operator com o seu `settings.xml` | Funciona: ligue o workspace opcional `maven_settings` ao Secret; o log diz `copied from optional workspace maven-settings` | No Pipeline, `workspaces: [{name: maven_settings, workspace: maven_config}]` na tarefa |
| Task `maven` do Operator sem espelho nem `settings.xml` | Falha igual à do E1, com `central (https://repo.maven.apache.org/maven2)` | `MAVEN_MIRROR_URL` ou `maven_settings` |
| O `settings.xml` tem usuário e senha (`<servers>`) | A Task `maven` do Operator imprime o `settings.xml` inteiro no log | Use o workspace `server_secret` (chaves `username` e `password`) em vez de escrever a senha no arquivo (`NÃO VERIFICADO` aqui) |
| O log mostra o host do Nexus com erro 401 ou 404 | O espelho chegou; o defeito está na URL do repositório ou na credencial (`NÃO VERIFICADO` aqui) | Confira o caminho `/repository/NOME/` e o acesso ao repositório |

A Task `maven` do Operator grava o diretório `maven-generate/` dentro do projeto, no workspace. Por isso a Task `fetch-source` deste exercício apaga e recria o diretório `app` a cada execução.

## Onde achar sem internet

- No próprio cluster: `tkn task describe maven -n openshift-pipelines` mostra o parâmetro `MAVEN_MIRROR_URL` e o workspace `maven_settings`.
- Sintaxe de workspace no `tkn`: `tkn pipeline start --help` (procure por `--workspace`: `secret=`, `config=`, `claimName=`, `volumeClaimTemplateFile=`).
- Documentação do OpenShift Pipelines: o endereço está em [Onde achar na documentação](README.md#onde-achar-na-documentação), no README da T8.
