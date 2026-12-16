# T8 — Reforço: Maven e Nexus no pipeline (30 minutos)

**Status: VALIDADO NO CLUSTER em 2026-12-16** (OpenShift 5.0.0, Pipelines Operator 1.24.4, executado como `developer`). Exercício autoral; requer o Pipelines Operator e o Nexus do lab. Use `bash scripts/preparar-maven-nexus.sh`. Namespace: `maven-nexus`.

Cenário: o Pipeline `maven-ci` compila uma aplicação Java, mas a execução falha porque o Maven não encontra as dependências. Os artefatos estão no Nexus do laboratório, no repositório `maven-public`:

```text
http://nexus.ex288-v3-infra.svc:8081/repository/maven-public/
```

O preparo cria o ConfigMap `hello-maven-src` (o projeto Maven, com o `pom.xml`), as Tasks `fetch-source` (copia o projeto para o workspace, no lugar de um `git-clone`) e `mvn-package`, o Pipeline `maven-ci` e o PVC `maven-work`. Os manifests iniciais estão em `apps/pipeline/maven-nexus/maven-ci.yaml`; copie para uma área de trabalho antes de editar. Rodar o preparo de novo devolve o projeto ao estado inicial.

**Não altere o `pom.xml` nem o ConfigMap `hello-maven-src`.** A correção é na configuração que o Maven recebe do pipeline, não no projeto.

**E1 — Corrigir com settings.xml em um workspace.**

- Inicie o Pipeline `maven-ci` com o workspace `shared` no PVC `maven-work` e leia o log da falha: de qual endereço o Maven tentou baixar?
- Crie o Secret `maven-settings` com a chave `settings.xml`, contendo um espelho (`<mirror>`) de todos os repositórios para a URL do Nexus acima.
- Faça a Task `mvn-package` receber esse arquivo por um workspace chamado `maven_config` e usá-lo no comando `mvn`.
- Declare o workspace `maven_config` no Pipeline `maven-ci` e repasse-o à tarefa `build`.
- Execute de novo, ligando `maven_config` ao Secret. Obtenha `Succeeded`: o log deve mostrar a dependência `org.ex288:ex288-hello:1.0` baixada do Nexus e `BUILD SUCCESS`.

**E2 — Corrigir com a Task maven do Operator.**

- Crie o Pipeline `maven-ci-op` com o workspace `shared`: a tarefa `fetch` usa a Task `fetch-source` e a tarefa `build` usa a Task `maven` do namespace `openshift-pipelines` (cluster resolver).
- Descubra os parâmetros e os workspaces dessa Task. Informe a URL do Nexus pelo parâmetro de espelho; o projeto fica no subdiretório `app` do workspace.
- Não entregue `settings.xml` neste exercício. Execute com o PVC `maven-work` e obtenha `Succeeded`, com a dependência baixada do Nexus.

Valide com `bash scripts/validar-maven-nexus.sh`. Limpe com `bash scripts/limpar-maven-nexus.sh`. A solução comentada está em `08-cicd-pipelines/reforco-maven-nexus-solucao.md`.

O cluster do lab tem acesso à internet: sem o espelho, o Maven baixa os plugins do repositório central e só falha na dependência que existe apenas no Nexus. Em um cluster sem internet a falha aparece já no primeiro download. O sinal no log é o mesmo nos dois casos: o endereço é o do repositório central, não o do Nexus.
