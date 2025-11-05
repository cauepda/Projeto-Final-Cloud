# Plano Oficial de Disaster Recovery (DR) / Cloud Exit
## Demay's Infra Company - Migração AWS → Google Cloud Platform

---

## 1. Escopo, Objetivo e Premissas

### 1.1 Contexto
A Demay's Infra Company opera uma plataforma crítica de conversão de imagens hospedada integralmente na AWS. Este documento estabelece procedimentos formais para migração completa da solução para Google Cloud Platform (GCP) em cenários de contingência.

### 1.2 Objetivo
Garantir continuidade operacional através de migração estruturada da AWS para GCP, minimizando impacto no negócio e preservando integridade dos dados.

### 1.3 Premissas
- **Nuvem de destino**: Google Cloud Platform
- **Região de destino**: us-central1 (equivalente a us-east-1)
- **Dados críticos**: ~500GB de imagens + 50GB de metadados DynamoDB
- **Usuários ativos**: ~1.000 usuários/mês
- **Disponibilidade atual**: 99.9% SLA

### 1.4 Cenários de Ativação
1. **Indisponibilidade regional AWS** (>4 horas)
2. **Falha prolongada de serviços críticos** (>8 horas)
3. **Exigência regulatória** (compliance/LGPD)
4. **Decisão estratégica** (custos/vendor lock-in)

---

## 2. Objetivos de Recuperação (RTO/RPO) e Cenários de Falha

### 2.1 RTO (Recovery Time Objective)

| Serviço | RTO | Justificativa |
|---------|-----|---------------|
| Site Estático | 2 horas | Deploy simples, baixa complexidade |
| API/EC2 | 4 horas | Requer configuração de VMs e load balancer |
| Lambda/Functions | 6 horas | Migração de código + triggers |
| DynamoDB/Firestore | 8 horas | Migração de dados + reindexação |
| ALB/Load Balancer | 3 horas | Configuração de rede + DNS |
| DNS/Certificados | 12 horas | Propagação DNS + validação SSL |

### 2.2 RPO (Recovery Point Objective)

| Serviço | RPO | Justificativa |
|---------|-----|---------------|
| Imagens S3 | 1 hora | Backup incremental contínuo |
| Metadados DynamoDB | 15 minutos | Export automático a cada 15min |
| Configurações | 0 minutos | IaC versionado no Git |
| Logs | 5 minutos | Streaming para GCP |

### 2.3 Estratégia Escolhida: **Cold Standby**

**Justificativa**: Balanceio entre custo e RTO aceitável para o negócio.

**Trade-offs**:
- ✅ **Custo baixo**: Sem recursos ativos no GCP
- ✅ **Simplicidade**: Menos componentes para manter
- ❌ **RTO maior**: 8-12 horas para ativação completa
- ❌ **Teste limitado**: Validação apenas simulada

---

## 3. Arquitetura-Alvo na Nuvem de Destino (GCP)

### 3.1 Desenho Lógico

```
[Cloud DNS] → [Cloud Load Balancer] → [Compute Engine VMs]
                                           ↓
[Cloud Storage] ← [Cloud Functions] ← [Firestore]
       ↓
[Cloud Storage] (site estático)
```

### 3.2 Componentes GCP

- **Frontend**: Cloud Storage + Cloud CDN
- **Backend**: Compute Engine + Managed Instance Groups
- **Processamento**: Cloud Functions (2nd gen)
- **Banco**: Firestore (modo nativo)
- **Storage**: Cloud Storage (multi-regional)
- **Rede**: VPC + Cloud Load Balancer
- **DNS**: Cloud DNS
- **Monitoramento**: Cloud Operations Suite

---

## 4. Mapeamento de Serviços AWS → GCP

| AWS | GCP Equivalente | Observações de Portabilidade |
|-----|-----------------|------------------------------|
| **S3 (uploads)** | Cloud Storage | ✅ APIs compatíveis; migração via gsutil |
| **S3 (website)** | Cloud Storage + CDN | ✅ Hosting estático nativo |
| **Lambda** | Cloud Functions | ⚠️ Runtime Python compatível; triggers diferentes |
| **DynamoDB** | Firestore | ❌ Schema NoSQL diferente; requer refatoração |
| **EC2** | Compute Engine | ✅ VMs Linux compatíveis |
| **ALB** | Cloud Load Balancer | ✅ Funcionalidade equivalente |
| **ASG** | Managed Instance Groups | ✅ Auto-scaling similar |
| **VPC** | VPC | ✅ Conceitos idênticos |
| **Security Groups** | Firewall Rules | ✅ Regras de rede equivalentes |
| **IAM** | Cloud IAM | ⚠️ Modelo de permissões similar, sintaxe diferente |
| **Route 53** | Cloud DNS | ✅ Gerenciamento DNS equivalente |
| **ACM** | Google-managed SSL | ✅ Certificados automáticos |
| **CloudWatch** | Cloud Operations | ✅ Monitoramento equivalente |

### 4.1 Riscos Críticos de Portabilidade

1. **DynamoDB → Firestore**: Maior complexidade
   - Estrutura de dados diferente (documentos vs items)
   - Queries e índices precisam ser reescritos
   - Chunking de Base64 pode precisar ajustes

2. **Lambda → Cloud Functions**: Triggers diferentes
   - S3 events vs Cloud Storage notifications
   - Configuração de IAM/permissões distinta

3. **Dependências AWS SDK**: Refatoração de código
   - boto3 → google-cloud-* libraries
   - Autenticação via service accounts

---

## 5. Procedimentos (Runbooks)

### 5.1 Preparação (Pré-crise)

**Pré-requisitos**:
- Conta GCP ativa com billing configurado
- Projeto GCP criado: `demays-dr-project`
- Service accounts configuradas
- Terraform/IaC preparado para GCP

**Passos**:
1. **Configurar projeto GCP** (30min)
   - Ativar APIs necessárias
   - Configurar billing e quotas
   - Criar service accounts

2. **Preparar infraestrutura** (60min)
   - Validar scripts Terraform para GCP
   - Configurar VPC e subnets
   - Preparar templates de VM

3. **Configurar backup contínuo** (45min)
   - Sync S3 → Cloud Storage (gsutil rsync)
   - Export DynamoDB → Cloud Storage
   - Backup de configurações

### 5.2 Ativação (Em Crise)

**Responsável**: Equipe DevOps
**Tempo estimado**: 8-12 horas

**Passos críticos**:

1. **Declarar ativação do DR** (15min)
   - Notificar stakeholders
   - Ativar equipe de crise
   - Documentar início do processo

2. **Provisionar infraestrutura GCP** (2h)
   ```bash
   # Deploy via Terraform
   cd terraform/gcp
   terraform init
   terraform plan -var="environment=dr"
   terraform apply -auto-approve
   ```

3. **Migrar dados** (4h)
   ```bash
   # Sync imagens S3 → Cloud Storage
   gsutil -m rsync -r -d s3://demays-uploads gs://demays-uploads-dr
   
   # Importar DynamoDB → Firestore
   python scripts/migrate_dynamodb_to_firestore.py
   ```

4. **Deploy aplicações** (2h)
   - Build e deploy da API no Compute Engine
   - Deploy Cloud Functions
   - Configurar Load Balancer

5. **Atualizar DNS** (30min)
   - Alterar registros para IPs do GCP
   - Validar propagação DNS

6. **Testes de validação** (1h)
   - Smoke tests de funcionalidade
   - Validar upload/conversão
   - Verificar integridade dos dados

### 5.3 Validação

**Critérios de sucesso**:
- [ ] Site estático acessível via novo DNS
- [ ] API respondendo com status 200 em `/health`
- [ ] Upload de imagem funcional
- [ ] Conversão Base64 operacional
- [ ] Listagem de imagens históricas
- [ ] Logs sendo coletados

**Checklist de validação**:
```bash
# Testes automatizados
curl -f https://demays-dr.example.com/health
python tests/integration_tests.py --env=dr
```

### 5.4 Rollback

**Cenário**: Falha na migração ou restauração da AWS

**Passos**:
1. **Parar tráfego para GCP** (5min)
   - Reverter DNS para AWS
   - Desativar load balancer GCP

2. **Validar AWS** (15min)
   - Verificar status dos serviços
   - Executar health checks

3. **Sincronizar dados** (variável)
   - Sync dados criados no GCP → AWS
   - Validar consistência

### 5.5 Comunicação

**Plano de comunicação**:

| Evento | Responsável | Audiência | Canal | Tempo |
|--------|-------------|-----------|-------|-------|
| Início DR | Tech Lead | Stakeholders | Email/Slack | Imediato |
| Progresso | DevOps | Equipe técnica | Slack | A cada hora |
| Conclusão | Tech Lead | Todos | Email | Ao finalizar |
| Post-mortem | Arquiteto | Liderança | Reunião | 24h após |

**Templates de comunicação**:
- **Início**: "DR ativado às [HORA] devido a [MOTIVO]. ETA: [TEMPO]. Updates a cada hora."
- **Progresso**: "DR em andamento. Concluído: [%]. Próximo: [ETAPA]. ETA: [TEMPO]."
- **Conclusão**: "DR concluído. Serviços operacionais em GCP. URL: [LINK]."

---

## 6. Rede, Segurança e Identidade

### 6.1 Mapeamento de Rede

| AWS | GCP | Configuração |
|-----|-----|--------------|
| VPC (10.0.0.0/16) | VPC (10.0.0.0/16) | Mesmo CIDR para compatibilidade |
| Subnet pública (10.0.1.0/24) | Subnet (10.0.1.0/24) | us-central1-a |
| Subnet privada (10.0.2.0/24) | Subnet (10.0.2.0/24) | us-central1-b |
| Internet Gateway | Cloud Router + NAT | Acesso à internet |
| Security Groups | Firewall Rules | Regras de porta equivalentes |

### 6.2 Segurança

| Componente | AWS | GCP | Migração |
|------------|-----|-----|----------|
| **Identidade** | IAM Roles | Service Accounts | Mapear permissões mínimas |
| **Rede** | Security Groups | Firewall Rules | Portas: 80, 443, 22 |
| **Certificados** | ACM | Google-managed SSL | Auto-renovação |
| **Secrets** | Systems Manager | Secret Manager | Migrar credenciais |
| **Logs** | CloudWatch | Cloud Logging | Centralizar auditoria |

### 6.3 Configurações de Segurança

```yaml
# Firewall rules equivalentes
- name: allow-http-https
  ports: [80, 443]
  source: 0.0.0.0/0
  
- name: allow-ssh
  ports: [22]
  source: 10.0.0.0/16
  
- name: allow-internal
  ports: [5000]
  source: 10.0.0.0/16
```

---

## 7. Custos da Transição

### 7.1 Custos Financeiros

#### 7.1.1 Egresso de Dados AWS
- **Imagens S3**: 500GB × $0.09/GB = $45
- **DynamoDB export**: 50GB × $0.10/GB = $5
- **Total egresso**: $50

#### 7.1.2 Recursos GCP (primeiro mês)
- **Compute Engine**: 2 × e2-medium × 730h × $0.067 = $98
- **Cloud Storage**: 500GB × $0.020 = $10
- **Firestore**: 50GB × $0.18 = $9
- **Load Balancer**: $18/mês
- **Cloud Functions**: 1M invocações × $0.40 = $0.40
- **Total GCP**: $135.40

#### 7.1.3 Custos Operacionais
- **Horas-equipe migração**: 40h × $100/h = $4.000
- **Consultoria especializada**: 16h × $200/h = $3.200
- **Testes e validação**: 8h × $100/h = $800
- **Total operacional**: $8.000

#### 7.1.4 Resumo Financeiro
| Categoria | Valor |
|-----------|-------|
| Egresso AWS | $50 |
| Recursos GCP (1º mês) | $135 |
| Horas-equipe | $8.000 |
| **TOTAL** | **$8.185** |

### 7.2 Cronograma de Execução

| Fase | Duração | Recursos | Custo |
|------|---------|----------|-------|
| Preparação | 2 semanas | 1 DevOps + 1 Dev | $2.000 |
| Migração | 3 dias | 2 DevOps + 1 Arquiteto | $4.800 |
| Validação | 1 semana | 1 QA + 1 DevOps | $1.200 |
| Estabilização | 1 semana | 1 DevOps | $800 |

### 7.3 Comparativo de Custos Mensais

| Serviço | AWS (atual) | GCP (projetado) | Diferença |
|---------|-------------|-----------------|-----------|
| Compute | $120 | $98 | -$22 (-18%) |
| Storage | $15 | $10 | -$5 (-33%) |
| Database | $25 | $9 | -$16 (-64%) |
| Network | $30 | $18 | -$12 (-40%) |
| **Total** | **$190** | **$135** | **-$55 (-29%)** |

---

## 8. Validação e Testes de DR

### 8.1 Plano de Testes

#### 8.1.1 Testes Funcionais
1. **Upload de imagem**
   - Gerar URL pré-assinada
   - Upload via browser
   - Validar trigger Cloud Function

2. **Conversão Base64**
   - Verificar processamento automático
   - Validar chunking para imagens >350KB
   - Confirmar armazenamento no Firestore

3. **Listagem e recuperação**
   - API `/api/images` retorna lista
   - API `/api/images/{id}` retorna Base64
   - Validar integridade dos dados

#### 8.1.2 Testes de Performance
```bash
# Teste de carga básico
ab -n 100 -c 10 https://demays-dr.example.com/api/images
```

#### 8.1.3 Testes de Segurança
- Validar HTTPS obrigatório
- Testar URLs pré-assinadas expiradas
- Verificar firewall rules

### 8.2 Critérios de Sucesso

| Teste | Critério | Meta |
|-------|----------|------|
| Disponibilidade | Uptime | >99% |
| Performance | Response time | <2s |
| Funcionalidade | Success rate | >95% |
| Segurança | Vulnerabilidades | 0 críticas |

### 8.3 Evidências de Teste

**Documentação obrigatória**:
- Screenshots de testes funcionais
- Relatórios de performance (response times)
- Logs de auditoria de segurança
- Validação de integridade de dados

**Simulação de DR**:
- Teste trimestral de ativação (sem migração real)
- Validação de backups mensais
- Drill de comunicação semestral

---

## 9. Riscos e Compliance

### 9.1 Matriz de Riscos

| Risco | Probabilidade | Impacto | Mitigação |
|-------|---------------|---------|-----------|
| **Falha na migração DynamoDB** | Média | Alto | Backup completo + rollback plan |
| **Incompatibilidade de código** | Baixa | Médio | Testes em ambiente staging |
| **Perda de dados durante sync** | Baixa | Alto | Checksums + validação |
| **Excesso de tempo de migração** | Média | Médio | Paralelização + automação |
| **Falha de DNS propagation** | Baixa | Alto | TTL baixo + múltiplos providers |
| **Estouro de orçamento** | Média | Baixo | Monitoramento de custos |

### 9.2 Compliance e LGPD

#### 9.2.1 Proteção de Dados
- **Criptografia**: Dados em trânsito e repouso
- **Localização**: Dados permanecem em território brasileiro/americano
- **Acesso**: Logs de auditoria completos
- **Retenção**: Políticas de lifecycle equivalentes

#### 9.2.2 Requisitos Regulatórios
- Notificação de mudança de processador (GCP)
- Atualização de contratos DPA
- Validação de certificações GCP (ISO 27001, SOC 2)

### 9.3 Plano de Contingência

**Se migração falhar**:
1. Rollback imediato para AWS
2. Análise de causa raiz
3. Correção e nova tentativa

**Se AWS não recuperar**:
1. Acelerar migração para GCP
2. Aceitar RTO estendido
3. Comunicação transparente com clientes

---

## 10. Responsáveis e Cronograma (RACI)

### 10.1 Matriz RACI

| Atividade | Tech Lead | DevOps | Arquiteto | QA | Negócio |
|-----------|-----------|--------|-----------|----|---------| 
| **Decisão de ativação** | A | C | C | I | R |
| **Preparação infraestrutura** | R | A | C | I | I |
| **Migração de dados** | A | R | C | I | I |
| **Deploy aplicações** | A | R | C | I | I |
| **Testes de validação** | C | C | I | R | A |
| **Atualização DNS** | A | R | C | I | I |
| **Comunicação** | R | C | I | I | A |
| **Post-mortem** | C | C | R | C | A |

**Legenda**: R=Responsável, A=Aprovador, C=Consultado, I=Informado

### 10.2 Cronograma Detalhado

#### Fase 1: Preparação (2 semanas)
- **Semana 1**: Setup GCP + IaC
- **Semana 2**: Testes + documentação

#### Fase 2: Ativação (3 dias)
- **Dia 1**: Infraestrutura + migração dados
- **Dia 2**: Deploy aplicações + testes
- **Dia 3**: DNS + validação final

#### Fase 3: Estabilização (1 semana)
- Monitoramento intensivo
- Ajustes de performance
- Documentação final

### 10.3 Contatos de Emergência

| Papel | Nome | Telefone | Email |
|-------|------|----------|-------|
| Tech Lead | [Nome] | [Telefone] | [Email] |
| DevOps Senior | [Nome] | [Telefone] | [Email] |
| Arquiteto Cloud | [Nome] | [Telefone] | [Email] |
| Gerente Produto | [Nome] | [Telefone] | [Email] |

---

## Conclusão

Este plano estabelece procedimentos estruturados para migração da plataforma Demay's da AWS para Google Cloud Platform, garantindo continuidade operacional com RTO de 8-12 horas e RPO de 15 minutos para dados críticos.

A estratégia cold standby oferece equilíbrio adequado entre custo ($8.185 inicial) e disponibilidade para o perfil de negócio atual.

**Próximos passos**:
1. Aprovação formal do plano
2. Setup da conta GCP
3. Implementação dos scripts de migração
4. Teste simulado trimestral

---

**Documento aprovado por**: Cauê D'Agostinho & Enzo Junqueira
**Data**: 2025-11-05
**Versão**: 1.0
**Próxima revisão**: 2025-05-05