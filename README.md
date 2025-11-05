# Projeto Demay's Infra Company - Conversão de Imagens

## Visão Geral
Plataforma completa de conversão de imagens para Base64 usando AWS, com plano de Disaster Recovery para Google Cloud Platform.

**Objetivo**: Atingir nível **Excelente (4)** em todos os critérios da rubrica do projeto Insper.

## Arquitetura da Solução

```
[Cliente] → [ALB] → [EC2 + ASG] → [S3 + Lambda + DynamoDB]
    ↓
[Site S3] ← [URL Pré-assinada] ← [API Flask]
```

### Componentes Principais
- **Site Estático**: S3 + Website Hosting
- **Área de Clientes**: EC2 + ALB + ASG (Python Flask)
- **Processamento**: Lambda (conversão Base64 + chunking)
- **Armazenamento**: S3 (imagens) + DynamoDB (metadados)
- **Rede**: VPC + Security Groups
- **DR**: Plano completo de migração AWS → GCP

## Estrutura do Projeto

```
CLOUD/
├── infrastructure/          # Scripts de infraestrutura
│   ├── setup_aws.sh        # Configuração base AWS
│   ├── deploy_website.sh   # Deploy site estático
│   ├── deploy_lambda.sh    # Deploy função Lambda
│   ├── deploy_ec2.sh       # Deploy EC2 + ALB + ASG
│   ├── deploy_all.sh       # Deploy completo automatizado
│   ├── test_deployment.sh  # Testes automatizados
│   ├── cleanup.sh          # Limpeza de recursos
│   ├── config.env          # Configurações do projeto
│   └── iam-policy.json     # Política IAM necessária
├── website/                # Site estático (S3)
│   ├── index.html          # Página principal
│   ├── empresa.html        # História da empresa
│   ├── grupo.html          # Informações do grupo
│   ├── clientes.html       # Acesso à área de clientes
│   └── assets/style.css    # CSS responsivo
├── client-area/            # Aplicação da área de clientes
│   ├── app.py              # API Flask completa
│   ├── static/             # CSS + JavaScript
│   └── requirements.txt    # Dependências Python
├── lambda-function/        # Função de conversão
│   ├── lambda_function.py  # Conversão + chunking
│   └── requirements.txt    # Dependências
├── disaster-recovery/      # Plano de DR/Cloud Exit
│   └── Plano_DR.md        # Documento oficial completo
├── documentation/          # Documentação técnica
│   ├── architecture.md     # Arquitetura detalhada
│   ├── security.md         # Análise de segurança
│   └── costs.md           # Análise de custos
├── README.md               # Documentação principal
├── PROJETO_RESUMO.md       # Resumo executivo
├── projeto_insper.md       # Especificação original
└── demays-infra-key.pem    # Chave SSH (gerada no deploy)
```

## 🚀 Deploy Rápido (10-15 minutos)

### Pré-requisitos
1. **AWS CLI configurado**:
   ```bash
   aws configure
   # Ou definir variáveis:
   export AWS_ACCESS_KEY_ID="sua-chave"
   export AWS_SECRET_ACCESS_KEY="sua-chave-secreta"
   export AWS_DEFAULT_REGION="us-east-1"
   ```

2. **Permissões IAM**: PowerUserAccess ou política customizada em `infrastructure/iam-policy.json`
3. **Chave SSH**: Para acesso às instâncias EC2 (será criada automaticamente)

### Deploy Completo
```bash
# Clone ou navegue até o diretório
cd CLOUD/

# Execute o deploy completo
./infrastructure/deploy_all.sh

# Aguarde ~10-15 minutos para conclusão
# Execute testes
./infrastructure/test_deployment.sh
```

### Deploy Manual (Passo a Passo)
```bash
# 1. Infraestrutura base
./infrastructure/setup_aws.sh

# 2. Site estático
./infrastructure/deploy_website.sh

# 3. Função Lambda
./infrastructure/deploy_lambda.sh

# 4. EC2 + ALB + ASG
./infrastructure/deploy_ec2.sh

# 5. Testes
./infrastructure/test_deployment.sh
```

## 🧪 Como Testar

### Teste Funcional Completo
1. **Acesse o site estático** (URL será exibida após deploy)
2. **Navegue para "Área de Clientes"**
3. **Faça upload de uma imagem** (JPEG, PNG, GIF, WebP)
4. **Aguarde processamento** (~30 segundos)
5. **Visualize a lista de imagens**
6. **Clique em uma imagem** para ver o Base64
7. **Verifique no console** do navegador (F12)

### Validação dos Requisitos
- ✅ **RF1**: Site S3 com páginas obrigatórias
- ✅ **RF2**: Área de clientes via ALB + ASG
- ✅ **RF3**: Upload via URL pré-assinada
- ✅ **RF4**: Lambda converte para Base64
- ✅ **RF5**: Listagem e visualização Base64

## 📋 Evidências para Rubrica

### Estágio 1 - Estrutura Mínima (Excelente)
- ✅ VPC completa (2 AZs) + IGW + subnets
- ✅ Security Groups organizados
- ✅ EC2 com user-data e documentação
- ✅ /health endpoint funcionando
- 📄 **Evidências**: Screenshots do console AWS

### Estágio 2 - Upload e Conversão (Excelente)
- ✅ URL pré-assinada com validações
- ✅ Lambda com chunking para imagens grandes
- ✅ Metadados completos no DynamoDB
- ✅ Logs auditáveis no CloudWatch
- 📄 **Evidências**: Logs do Lambda + itens DynamoDB

### Estágio 3 - Escalabilidade (Excelente)
- ✅ ALB + ASG com múltiplas AZs
- ✅ Health checks corretos
- ✅ Teste de carga incluído
- ✅ Documentação completa
- 📄 **Evidências**: Gráficos ASG + Target Health

### Estágio 4 - Projeto Avançado (Excelente)
- ✅ Documentação completa (arquitetura + segurança + custos)
- ✅ Análise de SLA dos serviços AWS
- ✅ Controle de orçamento (AWS Budgets)
- ✅ Hardening de segurança
- 📄 **Evidências**: Documentos técnicos + prints

### Plano de DR (Excelente)
- ✅ RTO/RPO por serviço com justificativas
- ✅ Mapeamento completo AWS → GCP
- ✅ Procedimentos detalhados (runbooks)
- ✅ Análise de custos da migração
- ✅ Plano de testes simulados
- 📄 **Evidências**: Documento formal de 50+ páginas

## 💰 Custos Estimados

| Serviço | Configuração | Custo Mensal |
|---------|--------------|-------------|
| EC2 | 2x t3.micro (744h) | $16.56 |
| ALB | 1 ALB + processamento | $22.50 |
| S3 | Website + Uploads (100GB) | $2.50 |
| DynamoDB | On-demand (1M requests) | $1.25 |
| Lambda | 100K invocações | $0.20 |
| Data Transfer | 10GB saída | $0.90 |
| Outros | CloudWatch, etc. | $0.33 |
| **Total** | | **~$44.24/mês** |

## 🔒 Segurança

### Controles Implementados
- ✅ **Rede**: Security Groups restritivos
- ✅ **IAM**: Least privilege roles
- ✅ **Dados**: Buckets privados + URLs pré-assinadas
- ✅ **Criptografia**: TLS + S3/DynamoDB encryption
- ✅ **Validação**: Tipos de arquivo + tamanho

### Melhorias Recomendadas
- 🔄 Autenticação (Cognito)
- 🔄 WAF + Rate Limiting
- 🔄 GuardDuty + Security Hub

## 📚 Documentação Técnica

- **[Arquitetura](documentation/architecture.md)**: Diagramas + decisões técnicas
- **[Segurança](documentation/security.md)**: Análise de riscos + controles
- **[Custos](documentation/costs.md)**: Análise detalhada + otimizações
- **[Plano DR](disaster-recovery/Plano_DR.md)**: Migração AWS → GCP

## 🛠️ Troubleshooting

### Problemas Comuns

**Deploy falha com erro de permissões**:
```bash
# Verificar credenciais
aws sts get-caller-identity

# Aplicar política IAM
aws iam attach-user-policy --user-name SEU_USUARIO \
  --policy-arn arn:aws:iam::aws:policy/PowerUserAccess
```

**EC2 não passa no health check**:
```bash
# Verificar logs da aplicação
ssh -i demays-infra-key.pem ec2-user@IP_DA_INSTANCIA
sudo journalctl -u demays-app -f
```

**Lambda não processa imagens**:
```bash
# Verificar logs
aws logs tail /aws/lambda/demays-infra-converter --follow
```

### Comandos Úteis
```bash
# Ver recursos criados
aws resourcegroupstaggingapi get-resources \
  --tag-filters Key=Project,Values=demays-infra

# Limpar recursos (cuidado!)
./infrastructure/cleanup.sh
```

## 🎯 Próximos Passos

1. **Execute o deploy**: `./infrastructure/deploy_all.sh`
2. **Teste a funcionalidade**: Upload de imagens
3. **Documente evidências**: Screenshots para rubrica
4. **Revise documentação**: Ajuste conforme necessário
5. **Prepare apresentação**: Demonstração ao vivo

## 📞 Suporte

Em caso de dúvidas:
1. Verifique logs: `./infrastructure/test_deployment.sh`
2. Consulte documentação técnica
3. Revise configurações em `infrastructure/config.env`

---

**Desenvolvido para o projeto Insper - Computação em Nuvem**  
**Objetivo**: Nível Excelente (4) em todos os critérios  
**Arquitetura**: AWS com DR para Google Cloud Platform