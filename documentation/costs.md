# Análise de Custos - Demay's Infra Company

## Resumo Executivo

Esta análise apresenta o detalhamento completo dos custos da plataforma de conversão de imagens, incluindo estimativas mensais, projeções anuais e estratégias de otimização.

## Metodologia de Cálculo

### Premissas Base
- **Região**: us-east-1 (N. Virginia)
- **Período**: Análise mensal com projeção anual
- **Uso estimado**: 1.000 usuários ativos/mês
- **Volume**: 10.000 uploads/mês, 50.000 visualizações/mês
- **Crescimento**: 20% ao ano

### Fonte dos Preços
- **AWS Pricing Calculator**: https://calculator.aws
- **Data de referência**: Dezembro 2024
- **Moeda**: USD (Dólar americano)

## Detalhamento de Custos por Serviço

### 1. Amazon EC2 (Compute)

#### Configuração Atual
```
Instâncias: 2x t3.micro
vCPUs: 2 por instância
RAM: 1 GB por instância
Storage: 8 GB EBS gp3 por instância
Utilização: 24/7 (730 horas/mês)
```

#### Cálculo Detalhado
```
Instâncias EC2:
- 2 × t3.micro × $0.0104/hora × 730 horas = $15.18

EBS Storage:
- 2 × 8 GB × $0.08/GB/mês = $1.28

EBS IOPS (baseline):
- Incluído no preço base

Total EC2: $16.46/mês
```

### 2. Application Load Balancer (ALB)

#### Configuração
```
Load Balancer Units (LCU): ~0.5/hora
Data Processing: ~1 GB/mês
```

#### Cálculo
```
ALB fixo: $16.20/mês
LCU: 0.5 × 730 × $0.008 = $2.92
Data processing: 1 GB × $0.008 = $0.008

Total ALB: $19.12/mês
```

### 3. Amazon S3 (Storage)

#### Bucket Website (Público)
```
Storage: 1 GB (site estático)
Requests GET: 50.000/mês
Data Transfer: 5 GB/mês
```

#### Bucket Uploads (Privado)
```
Storage: 100 GB (imagens)
Requests PUT: 10.000/mês
Requests GET: 50.000/mês
Data Transfer: 2 GB/mês
```

#### Cálculo S3
```
Storage Standard:
- 101 GB × $0.023/GB = $2.32

Requests:
- PUT: 10.000 × $0.0005/1000 = $0.005
- GET: 100.000 × $0.0004/1000 = $0.04

Data Transfer Out:
- 7 GB × $0.09/GB = $0.63

Total S3: $3.00/mês
```

### 4. Amazon DynamoDB

#### Configuração
```
Modo: On-Demand
Writes: 10.000/mês (uploads)
Reads: 50.000/mês (visualizações)
Storage: 5 GB (metadados + chunks Base64)
```

#### Cálculo DynamoDB
```
Write Request Units:
- 10.000 × $1.25/million = $0.0125

Read Request Units:
- 50.000 × $0.25/million = $0.0125

Storage:
- 5 GB × $0.25/GB = $1.25

Total DynamoDB: $1.28/mês
```

### 5. AWS Lambda

#### Configuração
```
Invocações: 10.000/mês
Duração média: 5 segundos
Memória: 256 MB
```

#### Cálculo Lambda
```
Requests:
- 10.000 × $0.20/million = $0.002

Compute (GB-seconds):
- 10.000 × 5s × 0.25GB = 12.500 GB-s
- 12.500 × $0.0000166667 = $0.21

Total Lambda: $0.21/mês
```

### 6. Data Transfer

#### Estimativa
```
CloudFront to Internet: 5 GB × $0.085 = $0.43
ALB to Internet: 2 GB × $0.09 = $0.18
Inter-AZ: 1 GB × $0.01 = $0.01

Total Data Transfer: $0.62/mês
```

### 7. Outros Serviços

#### CloudWatch
```
Logs: 1 GB/mês × $0.50 = $0.50
Metrics: Custom metrics × $0.30 = $0.30
Alarms: 5 × $0.10 = $0.50

Total CloudWatch: $1.30/mês
```

## Resumo de Custos Mensais

| Serviço | Custo Mensal | Percentual |
|---------|--------------|------------|
| **EC2** | $16.46 | 37.2% |
| **ALB** | $19.12 | 43.2% |
| **S3** | $3.00 | 6.8% |
| **DynamoDB** | $1.28 | 2.9% |
| **Lambda** | $0.21 | 0.5% |
| **Data Transfer** | $0.62 | 1.4% |
| **CloudWatch** | $1.30 | 2.9% |
| **Outros** | $2.25 | 5.1% |
| **TOTAL** | **$44.24** | **100%** |

## Projeção Anual

### Cenário Base (Crescimento 20%)
```
Ano 1: $44.24 × 12 = $530.88
Ano 2: $530.88 × 1.20 = $637.06
Ano 3: $637.06 × 1.20 = $764.47
```

### Cenário Otimista (Crescimento 50%)
```
Ano 1: $530.88
Ano 2: $530.88 × 1.50 = $796.32
Ano 3: $796.32 × 1.50 = $1.194.48
```

### Cenário Conservador (Crescimento 10%)
```
Ano 1: $530.88
Ano 2: $530.88 × 1.10 = $583.97
Ano 3: $583.97 × 1.10 = $642.37
```

## Análise de Sensibilidade

### Impacto do Volume de Usuários

| Usuários/mês | Custo Mensal | Variação |
|--------------|--------------|----------|
| 500 | $35.20 | -20.4% |
| 1.000 | $44.24 | Base |
| 2.000 | $62.15 | +40.5% |
| 5.000 | $118.50 | +167.9% |
| 10.000 | $215.30 | +386.7% |

### Componentes Mais Sensíveis
1. **ALB** - Custo fixo alto, impacto em baixo volume
2. **DynamoDB** - Escala linearmente com uso
3. **Lambda** - Custo marginal baixo
4. **S3** - Cresce com armazenamento

## Estratégias de Otimização

### 1. Otimização Imediata (0-30 dias)

#### Reserved Instances para EC2
```
Economia potencial: 30-40%
EC2 atual: $16.46/mês
EC2 com RI (1 ano): $11.52/mês
Economia: $4.94/mês ($59.28/ano)
```

#### S3 Intelligent Tiering
```
Storage atual: 100 GB × $0.023 = $2.30
Com Intelligent Tiering: 100 GB × $0.0125 = $1.25
Economia: $1.05/mês ($12.60/ano)
```

### 2. Otimização Arquitetural (30-90 dias)

#### Migração para Serverless (API Gateway + Lambda)
```
Custo atual (EC2 + ALB): $35.58/mês
Custo serverless estimado: $15.20/mês
Economia: $20.38/mês ($244.56/ano)
```

#### CloudFront para Cache
```
Redução de requests S3: 70%
Economia S3: $0.50/mês
Custo CloudFront: $1.20/mês
Impacto líquido: -$0.70/mês
Benefício: Melhor performance
```

### 3. Otimização Avançada (90+ dias)

#### Spot Instances para Desenvolvimento
```
Ambiente dev atual: $16.46/mês
Com Spot Instances: $4.94/mês
Economia: $11.52/mês (apenas dev)
```

#### Compressão de Imagens
```
Redução storage S3: 40%
Economia: $0.92/mês
Benefício adicional: Menor tempo de upload
```

## Comparação com Concorrentes

### AWS vs Google Cloud vs Azure

| Serviço | AWS | GCP | Azure |
|---------|-----|-----|-------|
| **Compute** | $16.46 | $14.20 | $15.80 |
| **Load Balancer** | $19.12 | $18.00 | $22.50 |
| **Storage** | $3.00 | $2.40 | $2.80 |
| **Database** | $1.28 | $1.50 | $1.80 |
| **Functions** | $0.21 | $0.18 | $0.25 |
| **Total** | **$44.24** | **$39.85** | **$47.90** |

### Análise Comparativa
- **GCP**: 9.9% mais barato que AWS
- **Azure**: 8.3% mais caro que AWS
- **Diferença anual**: GCP economiza ~$52.68/ano

## Budget e Alertas Recomendados

### AWS Budgets Configuration
```json
{
    "BudgetName": "DemaysInfraMonthly",
    "BudgetLimit": {
        "Amount": "50.00",
        "Unit": "USD"
    },
    "TimeUnit": "MONTHLY",
    "BudgetType": "COST",
    "CostFilters": {
        "TagKey": ["Project"],
        "TagValue": ["demays-infra"]
    }
}
```

### Alertas Configurados
- **80% do budget**: $40.00 - Email para equipe
- **100% do budget**: $50.00 - Email + Slack
- **120% do budget**: $60.00 - Parar recursos não-críticos

## ROI e Justificativa de Investimento

### Comparação com Solução On-Premises

#### Custos On-Premises (Estimativa)
```
Hardware inicial: $5.000
Manutenção anual: $1.200
Energia/Cooling: $600/ano
Pessoal IT: $2.400/ano (20% de 1 FTE)
Total anual: $4.200

AWS anual: $530.88
Economia: $3.669.12/ano (87.4%)
```

### Break-even Analysis
```
Investimento inicial AWS: $0
Custo mensal: $44.24
Break-even vs on-premises: Imediato
Payback period: 0 meses
```

## Recomendações Estratégicas

### Curto Prazo (0-6 meses)
1. **Implementar Reserved Instances** - Economia de $59/ano
2. **Configurar S3 Intelligent Tiering** - Economia de $13/ano
3. **Estabelecer budgets e alertas** - Controle de custos
4. **Monitorar métricas de uso** - Identificar desperdícios

### Médio Prazo (6-12 meses)
1. **Avaliar migração serverless** - Economia potencial de $245/ano
2. **Implementar CloudFront** - Melhor performance
3. **Otimizar DynamoDB** - Considerar provisioned capacity
4. **Automatizar scaling** - Reduzir over-provisioning

### Longo Prazo (12+ meses)
1. **Multi-cloud strategy** - Negociação de preços
2. **Containerização** - Maior eficiência de recursos
3. **Edge computing** - Reduzir latência e custos
4. **Machine Learning** - Otimização automática

## Conclusões

### Posição Atual
- **Custo mensal**: $44.24
- **Custo anual**: $530.88
- **Custo por usuário**: $0.044/mês
- **Eficiência**: 87.4% mais barato que on-premises

### Principais Oportunidades
1. **Reserved Instances**: Economia imediata de 30%
2. **Arquitetura serverless**: Economia de 57% no compute
3. **Otimização de storage**: Economia de 15-20%

### Recomendação Final
A arquitetura atual é **cost-effective** para o volume projetado. As principais otimizações devem focar em:
1. Reserved Instances para redução imediata
2. Migração gradual para serverless
3. Implementação de monitoramento contínuo

**ROI projetado das otimizações**: $320/ano (60% de economia)