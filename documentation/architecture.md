# Arquitetura da Solução - Demay's Infra Company

## Visão Geral

A plataforma de conversão de imagens foi projetada seguindo princípios de arquitetura serverless e microserviços, garantindo alta disponibilidade, escalabilidade e cost-effectiveness.

## Diagrama de Arquitetura

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   Cliente   │───►│     ALB     │───►│ EC2 + ASG   │
│  (Browser)  │    │ (us-east-1) │    │ (Flask API) │
└─────────────┘    └─────────────┘    └─────────────┘
       │                                      │
       ▼                                      ▼
┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│ S3 Website  │    │ S3 Uploads  │───►│   Lambda    │
│ (Estático)  │    │ (Privado)   │    │ (Converter) │
└─────────────┘    └─────────────┘    └─────────────┘
                                             │
                                             ▼
                                    ┌─────────────┐
                                    │  DynamoDB   │
                                    │ (Metadados) │
                                    └─────────────┘
```

## Componentes da Arquitetura

### 1. Frontend (Site Estático)
- **Serviço**: Amazon S3 + Website Hosting
- **Função**: Hospedagem do site institucional
- **Características**:
  - Páginas: Home, Empresa, Grupo, Área de Clientes
  - HTML/CSS/JavaScript responsivo
  - Integração com área de clientes via ALB

### 2. Área de Clientes (Backend API)
- **Serviço**: Amazon EC2 + Application Load Balancer + Auto Scaling Group
- **Tecnologia**: Python Flask + Gunicorn
- **Função**: API REST para gerenciamento de imagens
- **Endpoints**:
  - `GET /health` - Health check
  - `POST /api/upload-url` - Gerar URL pré-assinada
  - `GET /api/images` - Listar imagens
  - `GET /api/images/{id}` - Obter Base64 da imagem

### 3. Processamento de Imagens
- **Serviço**: AWS Lambda
- **Runtime**: Python 3.9
- **Trigger**: S3 ObjectCreated events
- **Função**: Conversão de imagens para Base64 com chunking

### 4. Armazenamento
- **Imagens**: Amazon S3 (bucket privado)
- **Metadados**: Amazon DynamoDB
- **Estrutura DynamoDB**:
  ```
  Partition Key: imageId (String)
  Sort Key: chunkIndex (String)
  
  Tipos de registros:
  - META: metadados da imagem
  - 000000, 000001, ...: chunks Base64
  ```

### 5. Rede e Segurança
- **VPC**: 10.0.0.0/16
- **Subnets**: 
  - Pública 1a: 10.0.1.0/24
  - Pública 1b: 10.0.2.0/24
- **Security Groups**:
  - ALB: 80, 443 (0.0.0.0/0)
  - EC2: 5000 (ALB only), 22 (VPC only)

## Fluxo de Dados

### Upload de Imagem
1. **Cliente** acessa área de clientes via ALB
2. **Frontend** solicita URL pré-assinada à API
3. **API (EC2)** gera URL pré-assinada do S3
4. **Cliente** faz upload direto para S3
5. **S3** dispara evento ObjectCreated
6. **Lambda** processa imagem:
   - Lê arquivo do S3
   - Converte para Base64
   - Quebra em chunks (se >350KB)
   - Salva metadados + chunks no DynamoDB

### Recuperação de Imagem
1. **Cliente** solicita lista de imagens
2. **API** consulta DynamoDB (scan com filtro)
3. **Cliente** seleciona imagem específica
4. **API** busca chunks no DynamoDB
5. **API** recompõe Base64 e retorna

## Decisões Arquiteturais

### Por que URL Pré-assinada?
- **Segurança**: Cliente não precisa de credenciais AWS
- **Performance**: Upload direto para S3 (sem passar por EC2)
- **Custo**: Reduz tráfego e processamento no EC2

### Por que Chunking no DynamoDB?
- **Limitação**: DynamoDB tem limite de 400KB por item
- **Solução**: Quebrar Base64 em chunks de 350KB
- **Benefício**: Suporta imagens de qualquer tamanho

### Por que Auto Scaling Group?
- **Alta Disponibilidade**: Múltiplas AZs
- **Escalabilidade**: Ajuste automático de capacidade
- **Resiliência**: Substituição automática de instâncias falhas

## Padrões de Design Utilizados

### 1. Event-Driven Architecture
- S3 events → Lambda (processamento assíncrono)
- Desacoplamento entre upload e processamento

### 2. Microserviços
- Separação clara de responsabilidades
- API independente do processamento

### 3. Serverless First
- Lambda para processamento (sem gerenciamento de servidor)
- DynamoDB gerenciado
- S3 para armazenamento

### 4. Infrastructure as Code
- Scripts bash para automação
- Configuração versionada
- Reprodutibilidade

## Métricas e Monitoramento

### CloudWatch Metrics
- **EC2**: CPU, Memory, Network
- **ALB**: Request count, Latency, Error rate
- **Lambda**: Duration, Error count, Invocations
- **DynamoDB**: Read/Write capacity, Throttles

### Logs
- **Application**: Flask logs via CloudWatch Agent
- **Lambda**: CloudWatch Logs automático
- **ALB**: Access logs no S3

### Alertas Recomendados
- ALB 5xx errors > 5%
- Lambda errors > 1%
- DynamoDB throttling
- EC2 CPU > 80%

## Estimativa de Custos (Mensal)

| Serviço | Configuração | Custo Estimado |
|---------|--------------|----------------|
| EC2 | 2x t3.micro | $16.56 |
| ALB | 1 ALB + data processing | $22.50 |
| S3 | 100GB storage + requests | $2.50 |
| DynamoDB | On-demand, 1M requests | $1.25 |
| Lambda | 100K invocations | $0.20 |
| Data Transfer | 10GB out | $0.90 |
| **Total** | | **~$44/mês** |

## SLA e Performance

### Service Level Agreements
- **Disponibilidade**: 99.9% (baseado em SLA da AWS)
- **RTO**: 15 minutos (Auto Scaling)
- **RPO**: 0 minutos (dados persistidos imediatamente)

### Performance Targets
- **API Response Time**: < 500ms (95th percentile)
- **Image Processing**: < 30s para imagens até 10MB
- **Upload Speed**: Limitado pela conexão do cliente

## Segurança

### Controles Implementados
- **Rede**: Security Groups restritivos
- **Acesso**: IAM roles com least privilege
- **Dados**: Buckets privados, URLs pré-assinadas
- **Transporte**: HTTPS obrigatório (ALB)

### Compliance
- **Criptografia**: Em trânsito (TLS) e repouso (S3/DynamoDB)
- **Auditoria**: CloudTrail para todas as ações
- **Backup**: Versionamento S3, Point-in-time recovery DynamoDB

## Limitações Conhecidas

### Técnicas
- **Tamanho máximo**: 10MB por imagem (configurável)
- **Formatos**: Apenas imagens (JPEG, PNG, GIF, WebP)
- **Concorrência**: Lambda limitado a 1000 execuções simultâneas

### Operacionais
- **Região única**: us-east-1 (sem multi-region)
- **Backup**: Manual (não automatizado)
- **Monitoramento**: Básico (sem APM avançado)

## Roadmap de Melhorias

### Curto Prazo (1-2 meses)
- [ ] HTTPS no ALB com certificado SSL
- [ ] CloudWatch dashboards customizados
- [ ] Backup automatizado DynamoDB
- [ ] Testes de carga automatizados

### Médio Prazo (3-6 meses)
- [ ] Multi-region deployment
- [ ] CDN (CloudFront) para área de clientes
- [ ] API Gateway + Lambda (serverless API)
- [ ] Autenticação/autorização (Cognito)

### Longo Prazo (6+ meses)
- [ ] Machine Learning para análise de imagens
- [ ] Processamento de vídeo
- [ ] Mobile app
- [ ] Analytics avançado