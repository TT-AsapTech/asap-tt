# Teste Tecnico - Helm, Terraform e GitHub Actions

Este projeto sobe uma EC2 na AWS, prepara um cluster Kind dentro dela e faz o deploy de um Nginx com Helm. A mensagem exibida no `index.html` vem dos valores do chart e tambem pode ser sobrescrita pelo pipeline do GitHub Actions.

## Estrutura do repositorio

```text
.
|-- .github/workflows/deploy.yml
|-- charts/nginx-app
|-- terraform
|   |-- bootstrap
|   |-- backend.example.hcl
|   |-- main.tf
|   |-- outputs.tf
|   |-- terraform.tfvars.example
|   |-- user_data.sh
|   |-- variables.tf
|   `-- versions.tf
`-- README.md
```

## Como a solucao funciona

O fluxo foi dividido em duas partes.

Primeiro o Terraform cria a infraestrutura: bucket S3 para o state, tabela DynamoDB para lock, Security Group, chave SSH na AWS e a EC2. O `user_data.sh` roda na primeira inicializacao da instancia e instala Docker, kubectl, Helm e Kind.

Depois o GitHub Actions assume uma role na AWS via OIDC, valida o chart, libera temporariamente o IP do runner no Security Group, copia o chart para a EC2 e executa o `helm upgrade --install`.

## Helm chart

O chart fica em `charts/nginx-app`.

O chart inicial tinha problemas de indentacao no `Deployment` e nao trazia todos os recursos necessarios para atender ao enunciado. A correcao feita aqui separa os recursos em templates proprios e deixa os pontos configuraveis no `values.yaml`.

Ele cria:

- `Deployment` do Nginx.
- `Service` do tipo `ClusterIP`.
- `ConfigMap` com o `index.html`.
- `resources` de CPU/memoria para o Pod.

Principais ajustes:

- Corrigida a estrutura YAML do `Deployment`.
- Adicionado `Service` `ClusterIP` para expor o Nginx dentro do cluster.
- Adicionado `ConfigMap` para renderizar o `index.html` com mensagem parametrizada.
- Adicionado `_helpers.tpl` para padronizar nomes e labels usados pelos templates.
- Parametrizada a imagem do container em `values.yaml`.
- Configurados `requests` e `limits` de CPU/memoria.

A mensagem da pagina fica em `values.yaml`:

```yaml
app:
  message: "Hello World from Helm"
```

Exemplo de deploy manual:

```bash
helm upgrade --install nginx-app charts/nginx-app \
  --namespace asap-tt \
  --create-namespace \
  --set-string app.message="Teste manual funcionando"
```

## Terraform

### 1. Bootstrap do backend

O Terraform principal usa backend S3, mas esse bucket precisa existir antes do `terraform init`. Por isso existe a pasta `terraform/bootstrap`.

```bash
cd terraform/bootstrap
terraform init
terraform apply \
  -var="state_bucket_name=nome_do__bucket" \
  -var="lock_table_name=asap-tt-terraform-locks"
```

Esse passo cria o bucket S3 versionado e a tabela DynamoDB usada para lock.

### 2. Backend do projeto principal

Volte para `terraform/`:

```bash
cd ..
cp backend.example.hcl backend.hcl
```

Edite `backend.hcl` com o bucket criado no bootstrap:

```hcl
bucket         = "NOME_BUCKET"
key            = "asap-tt/dev/terraform.tfstate"
region         = "us-east-1"
dynamodb_table = "asap-tt-terraform-locks"
encrypt        = true
```

Depois inicialize:

```bash
terraform init -backend-config=backend.hcl
```

### 3. Variaveis locais

Crie o arquivo local de variaveis:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Exemplo:

```hcl
admin_ssh_cidr  = "IP_PUBLICO/32"
public_key_path = "~/.ssh/id_ed25519.pub"
instance_type   = "t3.micro"
```

Usei `t3.micro` para ficar compativel com Free Tier. Como a instancia e pequena para rodar Kind, o `user_data.sh` cria 2 GiB de swap.

### 4. Criar a EC2

```bash
terraform plan
terraform apply
```

Os outputs importantes sao:

```text
ec2_public_ip
ec2_public_dns
security_group_id
ssh_user
github_actions_role_arn
```

## Validacao manual

Depois do `terraform apply`, espere alguns minutos para o `user_data.sh` terminar.

Entre na EC2:

```bash
ssh -i ~/.ssh/id_ed25519 ubuntu@EC2_PUBLIC_IP
```

Valide as ferramentas:

```bash
docker --version
kind get clusters
kubectl cluster-info --context kind-asap-tt
helm version
```

Para testar o chart antes do pipeline:

```bash
scp -i ~/.ssh/id_ed25519 -r charts/nginx-app ubuntu@EC2_PUBLIC_IP:/tmp/nginx-app
ssh -i ~/.ssh/id_ed25519 ubuntu@EC2_PUBLIC_IP
```

Dentro da EC2:

```bash
helm upgrade --install nginx-app /tmp/nginx-app \
  --namespace asap-tt \
  --create-namespace \
  --set-string app.message="Teste manual funcionando"

kubectl get pods -n asap-tt
kubectl rollout status deployment/nginx-app-nginx-app -n asap-tt
kubectl port-forward svc/nginx-app-nginx-app 8080:80 -n asap-tt
```

Em outro terminal na EC2:

```bash
curl http://localhost:8080
```

## GitHub Actions

O workflow fica em `.github/workflows/deploy.yml`.

Secrets necessarios:

| Secret                  | Valor                                         |
| ----------------------- | --------------------------------------------- |
| `AWS_ROLE_ARN`          | Output `github_actions_role_arn`              |
| `EC2_SECURITY_GROUP_ID` | Output `security_group_id`                    |
| `EC2_HOST`              | Output `ec2_public_ip` ou `ec2_public_dns`    |
| `EC2_SSH_PRIVATE_KEY`   | Conteudo da chave privada `~/.ssh/id_ed25519` |

O workflow usa OIDC para autenticar na AWS sem salvar `AWS_ACCESS_KEY_ID` e `AWS_SECRET_ACCESS_KEY` no GitHub. A role criada pelo Terraform aceita tokens apenas deste repositorio e das branches configuradas em `github_oidc_branches`.

Fluxo de acesso do runner:

1. O workflow autentica na AWS via OIDC.
2. Descobre o IP publico atual do runner.
3. Libera temporariamente esse IP no Security Group da EC2 na porta `22`.
4. Configura a chave SSH a partir do secret `EC2_SSH_PRIVATE_KEY`.
5. Copia o chart para a EC2 e executa o deploy via SSH.
6. Remove a regra temporaria do Security Group ao final, mesmo em caso de falha.

O pipeline faz o mesmo deploy manual, mas injeta a mensagem com o commit:

```text
Hello World da ASAP - Deploy realizado via CI/CD (Commit: <sha>)
```

Depois do rollout, o workflow tambem faz um `curl` via port-forward dentro da EC2 para deixar o HTML retornado pelo Nginx registrado no log da execucao.

Quando executado manualmente por `workflow_dispatch`, o workflow tambem aceita o input `app-message`. Se ele for preenchido, essa mensagem substitui o prefixo padrao:

```text
<app-message> - Deploy realizado via CI/CD (Commit: <sha>)
```

## Nota sobre reutilizacao de pipelines

Mantive o workflow completo em `.github/workflows/deploy.yml` porque o enunciado pede que a automacao de deploy esteja dentro da pasta `.github/workflows` deste repositorio.

Em um ambiente com mais repositorios, eu separaria essa logica em reusable workflows e composite actions em um repositorio central da organizacao, por exemplo `actions-pipelines`. Assim, este repositorio ficaria apenas com a chamada do workflow reutilizavel e os parametros especificos da aplicacao.

Exemplo do caminho que eu seguiria em um cenario real:

```yaml
jobs:
  deploy:
    uses: org/actions-pipelines/.github/workflows/deploy-helm-ec2.yml@latest
    with:
      aws-region: us-east-1
      chart-path: charts/nginx-app
      release-name: nginx-app
      namespace: asap-tt
    secrets: inherit
```

Para esta entrega, preferi deixar tudo autocontido para facilitar a avaliacao e reproducao do teste.

## Controle de mudancas sensiveis

Adicionei `.github/CODEOWNERS` para indicar que alteracoes em `.github/workflows/` e `charts/` devem ser revisadas pelo time de DevOps/plataforma:

```text
/.github/workflows/ @TT-AsapTech/devops
/charts/ @TT-AsapTech/devops
```

Neste repositorio ele fica como exemplo de governanca. Em um ambiente real, isso seria combinado com branch protection ou rulesets exigindo review de code owners. Para a avaliacao do teste, o enforcement pode ficar desabilitado para nao bloquear ajustes ou testes feitos por quem for revisar a entrega.

## Melhorias futuras

- Substituir o SSH temporario por AWS Systems Manager Session Manager. Para isso, a EC2 precisaria de uma IAM Instance Profile com `AmazonSSMManagedInstanceCore`, SSM Agent ativo e conectividade com os endpoints do SSM.

Essa mudanca reduziria a superficie de ataque porque a porta `22` nao precisaria ser liberada para o runner, removeria a necessidade de manter uma chave privada SSH no GitHub Secrets e permitiria auditar sessoes/comandos pelo proprio ecossistema da AWS, como CloudTrail, CloudWatch Logs ou S3.

## Evidencias de validacao

A principal evidencia da execucao esta na aba **Actions** do repositorio, onde o workflow mostra a autenticacao via OIDC, o deploy com Helm, a validacao do rollout e o `curl` retornando o HTML servido pelo Nginx.

A solucao foi validada com:

- `terraform apply` em `terraform/bootstrap`, criando o bucket S3 versionado e a tabela DynamoDB para lock.
- `terraform apply` em `terraform/`, criando a EC2, Security Group, Key Pair e os recursos IAM/OIDC.
- `terraform state list` em `terraform/`, confirmando os recursos principais da infraestrutura.
- `terraform state list` em `terraform/bootstrap`, confirmando os recursos do backend remoto.
- `kubectl get pods -n asap-tt` e `kubectl rollout status`, confirmando o Pod em execucao e o rollout do Deployment.
- GitHub Actions executado com sucesso usando OIDC.
- `curl` no workflow retornando o HTML servido pelo Nginx apos o deploy.

## Limpeza

Para evitar custo depois do teste:

```bash
cd terraform
terraform destroy
```

Se tambem quiser remover o bucket/tabela do backend:

```bash
cd terraform/bootstrap
terraform destroy \
  -var="state_bucket_name=SEU_BUCKET" \
  -var="lock_table_name=asap-tt-terraform-locks"
```
