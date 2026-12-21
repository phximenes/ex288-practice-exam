# Simulado C — 3 horas

Cenários autorais de treinamento. Consulte os endereços e as credenciais dos serviços internos com `bash scripts/credenciais.sh --show`. Prepare cada questão pelo portal. Utilize os nomes especificados e mantenha os recursos nas respectivas namespaces. Não modifique a infraestrutura compartilhada.

Os testes HTTP abaixo usam `curl --resolve` para o CRC (IP padrão `127.0.0.1`). Se necessário, exporte `ROUTE_IP` com o IP do roteador antes de executá-los. Em ambiente com DNS funcional, pode remover a opção `--resolve`. Os testes complementam, mas não substituem, o corretor de recursos do cluster.

## Task 1 — Deploy a partir do Git

Utilize o namespace **amber**.

1. Disponibilize a aplicação **atlas** a partir da branch `dev` do repositório privado `webapp`, utilizando a imagem de construção `openshift/nodejs:22-ubi9` e as credenciais já disponíveis no Secret `git-creds`.
2. Durante a construção da imagem, as dependências npm devem ser obtidas do repositório `npm-public` do Nexus. Configure o endereço desse repositório no BuildConfig, na variável de ambiente de build `npm_config_registry`.
3. A aplicação deve receber a variável de ambiente `APP_MESSAGE` com o valor `atlas-c`.
4. Exponha o serviço por uma Route HTTP chamada `atlas` e uma segunda Route, `atlas-tls`, com terminação TLS edge e redirecionamento de HTTP para HTTPS.
5. As respostas da aplicação devem identificar a branch `dev` e apresentar a mensagem `atlas-c`.

**Teste HTTP da task:**
```bash
HOST=$(oc get route atlas -n amber -o jsonpath='{.spec.host}')
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/"

HOST=$(oc get route atlas-tls -n amber -o jsonpath='{.spec.host}')
curl -i --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/"

HOST=$(oc get route atlas-tls -n amber -o jsonpath='{.spec.host}')
curl -fsS -k --resolve "$HOST:443:${ROUTE_IP:-127.0.0.1}" "https://$HOST/"
```
**Retorno esperado:** JSON com branch `dev` e mensagem `atlas-c`; na Route TLS, HTTP redireciona para HTTPS e HTTPS apresenta a mesma aplicação.

## Task 2 — Deploy a partir de um Dockerfile

Utilize o namespace **basalt**.

1. Construa a imagem `forge:1.0` a partir do Dockerfile disponível na branch `main` do repositório privado `webapp-docker`. O BuildConfig deve se chamar `forge` e utilizar o Secret `git-creds`.
2. As dependências npm devem ser obtidas do repositório `npm-public` do Nexus. Mantenha essa configuração no BuildConfig, sem modificar o código-fonte.
3. Disponibilize a aplicação `forge` a partir da imagem construída. O diretório de dados da aplicação deve ser `/tmp`, configurado pela variável de ambiente `DATA_DIR`.
4. Exponha a aplicação por uma única Route `forge`, com terminação TLS edge, acessível tanto por HTTP quanto por HTTPS, sem redirecionamento.
5. Em ambos os protocolos, a resposta deve identificar a aplicação `webapp-docker` e o diretório de dados `/tmp`.

**Teste HTTP da task:**
```bash
HOST=$(oc get route forge -n basalt -o jsonpath='{.spec.host}')
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/"

HOST=$(oc get route forge -n basalt -o jsonpath='{.spec.host}')
curl -fsS -k --resolve "$HOST:443:${ROUTE_IP:-127.0.0.1}" "https://$HOST/"
```
**Retorno esperado:** HTTP e HTTPS retornam `webapp-docker` e `dataDir=/tmp`, sem redirecionamento HTTP.

## Task 3 — Source-to-Image

Utilize o namespace **jade**.

1. Disponibilize a aplicação `mosaic` a partir do repositório privado `webapp-s2i`, utilizando a estratégia Source, o builder `openshift/nodejs:22-ubi9` e o Secret `git-creds`.
2. O processo de construção deve utilizar o repositório `npm-public` do Nexus como registry npm. Configure o endereço desse repositório no BuildConfig, na variável de ambiente de build `npm_config_registry`.
3. A aplicação em execução deve receber a variável `APP_MESSAGE` com o valor `mosaic-c`, independentemente da configuração padrão do repositório.
4. Exponha a aplicação por uma Route HTTP chamada `mosaic`. O endpoint `/` deve apresentar a mensagem `mosaic-c` e `/build-info` deve identificar o Nexus utilizado durante a construção.

**Teste HTTP da task:**
```bash
HOST=$(oc get route mosaic -n jade -o jsonpath='{.spec.host}')
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/"
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/build-info"
```
**Retorno esperado:** Mensagem `mosaic-c` em `/` e endereço do Nexus em `/build-info`.

## Task 4 — Probes

Utilize o namespace **sequoia**.

O Deployment `beacon` está disponível e a aplicação demora aproximadamente 35 segundos para iniciar. O serviço utiliza a porta 8080.

1. Configure uma verificação de inicialização HTTP em `/healthz`, executada a cada 5 segundos, com timeout de 2 segundos e tolerância de 12 falhas consecutivas.
2. Configure uma verificação de prontidão HTTP em `/ready`, executada a cada 4 segundos, com timeout de 2 segundos e tolerância de 3 falhas consecutivas.
3. Configure uma verificação de atividade HTTP em `/healthz`, executada a cada 10 segundos, com timeout de 2 segundos e tolerância de 3 falhas consecutivas.
4. Mantenha duas réplicas prontas, sem reinícios dos containers.
5. Disponibilize a aplicação através de uma única Route `beacon`, com terminação TLS edge, que responda tanto por HTTP quanto por HTTPS sem redirecionamento.

**Teste HTTP da task:**
```bash
HOST=$(oc get route beacon -n sequoia -o jsonpath='{.spec.host}')
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/"
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/healthz"
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/ready"

HOST=$(oc get route beacon -n sequoia -o jsonpath='{.spec.host}')
curl -fsS -k --resolve "$HOST:443:${ROUTE_IP:-127.0.0.1}" "https://$HOST/"
```
**Retorno esperado:** HTTP e HTTPS 200 na aplicação; `/healthz` e `/ready` retornam HTTP 200 quando pronta.

## Task 5 — ConfigMaps e Secret

Utilize o namespace **pearl**.

O Deployment `cfgapp` e o Secret `db-access` já estão disponíveis.

1. Crie o ConfigMap `settings` a partir dos valores literais `GREETING=HelloC` e `LANG_CODE=pt-BR`.
2. Crie o ConfigMap `endpoint-config` a partir de um arquivo chamado `API_HOST`, cujo conteúdo deve ser `http://backend:8080`, sem quebra de linha ao final.
3. Disponibilize todas as chaves dos dois ConfigMaps como variáveis de ambiente da aplicação.
4. Disponibilize os valores `DB_USER` e `DB_PASSWORD` do Secret existente como variáveis de ambiente de mesmo nome. Preserve o Secret.
5. Adicione uma variável de ambiente chamada `POD_NAME` que receba automaticamente o nome do próprio pod em que a aplicação está sendo executada. O valor deve acompanhar a substituição ou recriação do pod.
6. Exponha a aplicação por uma Route HTTP chamada `cfgapp`. A resposta deve apresentar a saudação `HelloC`, o idioma `pt-BR`, o endereço `http://backend:8080`, o usuário `svc-c`, a indicação de senha configurada e o nome real do pod.

**Teste HTTP da task:**
```bash
HOST=$(oc get route cfgapp -n pearl -o jsonpath='{.spec.host}')
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/"
```
**Retorno esperado:** JSON com `HelloC`, `pt-BR`, `http://backend:8080`, `svc-c`, `hasPassword: true` e nome real do pod.

## Task 6 — Templates

Utilize o namespace **topaz**.

O repositório privado `templates-c` contém dois Templates, nos arquivos `build.yaml` e `deploy.yaml`.

1. O Template de construção utiliza um parâmetro que não está declarado. Identifique-o e corrija o Template.
2. Disponibilize os Templates `build-c` e `deploy-c` no namespace.
3. Utilize exclusivamente os Templates registrados no OpenShift para construir e disponibilizar a aplicação `prism`. A construção deve utilizar a branch `dev` do repositório privado `webapp`, o Secret `git-creds`, o builder Node.js 22 e o repositório npm-public do Nexus.
4. A aplicação deve apresentar a mensagem `prism-c` e identificar a branch `dev` ao ser acessada pela Route HTTP `prism`.
5. Mantenha ambos os Templates registrados e a aplicação operacional.

**Teste HTTP da task:**
```bash
HOST=$(oc get route prism -n topaz -o jsonpath='{.spec.host}')
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/"
```
**Retorno esperado:** Branch `dev` e mensagem `prism-c`.

## Task 7 — Helm

Utilize os namespaces **lotus-dev** e **lotus-prod**.

O chart `customer-c` está disponível no repositório autenticado `helm-hosted` do Nexus.

1. No namespace `lotus-dev`, instale a release `customer-dev`, versão `0.1.0`, com uma réplica. Configure o rótulo `stage=dev` no Deployment e nos pods e a mensagem `lotus-dev`.
2. No namespace `lotus-prod`, instale a release `customer-prod`, versão `0.1.0`, com uma réplica, rótulo `stage=prod` no Deployment e nos pods e mensagem `lotus-prod`.
3. Atualize a release de produção para a versão `0.2.0`, com duas réplicas. Preserve o rótulo e a mensagem e confirme que as duas réplicas estão prontas.
4. Retorne a release de produção à sua revisão inicial, preservando o histórico de alterações. O estado final deve utilizar a versão `0.1.0` com uma réplica.
5. As Routes `customer-dev` e `customer-prod` devem responder com as respectivas mensagens. Todas as configurações devem ser gerenciadas pelo Helm, sem editar o chart nem alterar manualmente os recursos implantados.

**Teste HTTP da task:**
```bash
HOST=$(oc get route customer-dev -n lotus-dev -o jsonpath='{.spec.host}')
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/"

HOST=$(oc get route customer-prod -n lotus-prod -o jsonpath='{.spec.host}')
curl -fsS --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" "http://$HOST/"
```
**Retorno esperado:** Mensagens `lotus-dev` e `lotus-prod`, respectivamente.

## Task 8 — Tekton

Utilize o namespace **phoenix**.

O repositório privado `tekton-reforco` contém uma aplicação Java, a configuração Maven `app/settings.xml` já preparada e manifests de Pipeline e Triggers. O build espera receber a URL do Nexus pela variável de ambiente `MAVEN_URL`. Não é necessário modificar o arquivo de configuração Maven.

1. Disponibilize os recursos de Pipeline fornecidos no repositório e investigue a falha da execução inicial.
2. A Pipeline `java-pipeline` deve aceitar um parâmetro string chamado `maven-url`. O PipelineRun `java-build` deve utilizar o valor `http://nexus.ex288-v3-infra.svc:8081/repository/maven-public/`. A construção Maven deve efetivamente resolver as dependências através desse endereço.
3. Corrija a execução sem modificar o código Java, o `pom.xml` nem o `settings.xml`. O PipelineRun `java-build` deve terminar com sucesso e a validação do artefato deve registrar `ARTIFACT_OK`.
4. Disponibilize os quatro recursos de Triggers fornecidos, de modo que eventos HTTP gerem novas execuções da Pipeline. O evento contém os campos `repository.clone_url` e `revision`; a execução gerada deve utilizar esses valores, o endereço Maven especificado e o workspace `source`.
5. Exponha o serviço `el-java-listener` por uma Route chamada `java-listener`. Execute o comando de teste abaixo após configurar os recursos.
6. A execução gerada, com prefixo `java-trigger-`, deve terminar com sucesso e registrar `ARTIFACT_OK`.

**Teste HTTP da task:**
```bash
HOST=$(oc get route java-listener -n phoenix -o jsonpath='{.spec.host}')
curl -i --resolve "$HOST:80:${ROUTE_IP:-127.0.0.1}" \
  -X POST "http://$HOST" \
  -H 'Content-Type: application/json' \
  -d '{"repository":{"clone_url":"http://gitea.ex288-v3-infra.svc:3000/ex288/tekton-reforco.git"},"revision":"main"}'
```
**Retorno esperado:** HTTP 202 (evento aceito); confirme a execução `java-trigger-*` em `Succeeded` e o log `ARTIFACT_OK`.
