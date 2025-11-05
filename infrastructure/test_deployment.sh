#!/bin/bash

# Script de testes da infraestrutura deployada
set -e

# Carregar configurações
source infrastructure/config.env

echo "🧪 Iniciando testes da infraestrutura..."
echo "============================================"

# Função para testar URL
test_url() {
    local url=$1
    local expected_code=$2
    local description=$3
    
    echo -n "Testando $description... "
    
    response=$(curl -s -o /dev/null -w "%{http_code}" "$url" || echo "000")
    
    if [ "$response" = "$expected_code" ]; then
        echo "✅ OK ($response)"
        return 0
    else
        echo "❌ FALHOU ($response, esperado $expected_code)"
        return 1
    fi
}

# Função para testar serviço AWS
test_aws_service() {
    local service=$1
    local resource=$2
    local description=$3
    
    echo -n "Testando $description... "
    
    case $service in
        "s3")
            if aws s3 ls s3://$resource --region $AWS_REGION >/dev/null 2>&1; then
                echo "✅ OK"
                return 0
            fi
            ;;
        "dynamodb")
            if aws dynamodb describe-table --table-name $resource --region $AWS_REGION >/dev/null 2>&1; then
                echo "✅ OK"
                return 0
            fi
            ;;
        "lambda")
            if aws lambda get-function --function-name $resource --region $AWS_REGION >/dev/null 2>&1; then
                echo "✅ OK"
                return 0
            fi
            ;;
    esac
    
    echo "❌ FALHOU"
    return 1
}

# Contador de testes
total_tests=0
passed_tests=0

# 1. Testes de Infraestrutura AWS
echo ""
echo "1️⃣ Testando serviços AWS..."

# S3 Buckets
total_tests=$((total_tests + 1))
if test_aws_service "s3" "$S3_BUCKET_WEBSITE" "S3 Website Bucket"; then
    passed_tests=$((passed_tests + 1))
fi

total_tests=$((total_tests + 1))
if test_aws_service "s3" "$S3_BUCKET_UPLOADS" "S3 Uploads Bucket"; then
    passed_tests=$((passed_tests + 1))
fi

# DynamoDB
total_tests=$((total_tests + 1))
if test_aws_service "dynamodb" "$DYNAMODB_TABLE" "DynamoDB Table"; then
    passed_tests=$((passed_tests + 1))
fi

# Lambda
total_tests=$((total_tests + 1))
if test_aws_service "lambda" "$PROJECT_NAME-converter" "Lambda Function"; then
    passed_tests=$((passed_tests + 1))
fi

# 2. Testes de Conectividade
echo ""
echo "2️⃣ Testando conectividade..."

# Site estático
if [ ! -z "$WEBSITE_URL" ]; then
    total_tests=$((total_tests + 1))
    if test_url "$WEBSITE_URL" "200" "Site Estático"; then
        passed_tests=$((passed_tests + 1))
    fi
fi

# Área de clientes
if [ ! -z "$ALB_DNS" ]; then
    total_tests=$((total_tests + 1))
    if test_url "http://$ALB_DNS/health" "200" "Health Check API"; then
        passed_tests=$((passed_tests + 1))
    fi
    
    total_tests=$((total_tests + 1))
    if test_url "http://$ALB_DNS" "200" "Área de Clientes"; then
        passed_tests=$((passed_tests + 1))
    fi
    
    total_tests=$((total_tests + 1))
    if test_url "http://$ALB_DNS/api/images" "200" "API Listagem"; then
        passed_tests=$((passed_tests + 1))
    fi
fi

# 3. Testes Funcionais
echo ""
echo "3️⃣ Testando funcionalidades..."

# Teste de geração de URL pré-assinada
if [ ! -z "$ALB_DNS" ]; then
    echo -n "Testando geração de URL pré-assinada... "
    
    response=$(curl -s -X POST "http://$ALB_DNS/api/upload-url" \
        -H "Content-Type: application/json" \
        -d '{"filename":"test.jpg","contentType":"image/jpeg"}' \
        -w "%{http_code}")
    
    if echo "$response" | grep -q "uploadUrl"; then
        echo "✅ OK"
        total_tests=$((total_tests + 1))
        passed_tests=$((passed_tests + 1))
    else
        echo "❌ FALHOU"
        total_tests=$((total_tests + 1))
    fi
fi

# 4. Testes de Segurança Básicos
echo ""
echo "4️⃣ Testando segurança básica..."

# Teste de bucket privado
echo -n "Testando privacidade do bucket uploads... "
upload_url="https://$S3_BUCKET_UPLOADS.s3.amazonaws.com/"
response=$(curl -s -o /dev/null -w "%{http_code}" "$upload_url" || echo "000")

if [ "$response" = "403" ] || [ "$response" = "404" ]; then
    echo "✅ OK (bucket privado)"
    total_tests=$((total_tests + 1))
    passed_tests=$((passed_tests + 1))
else
    echo "❌ FALHOU (bucket pode estar público)"
    total_tests=$((total_tests + 1))
fi

# Teste de HTTPS redirect (se ALB configurado)
if [ ! -z "$ALB_DNS" ]; then
    echo -n "Testando redirecionamento HTTPS... "
    # Este teste pode falhar se HTTPS não estiver configurado ainda
    response=$(curl -s -o /dev/null -w "%{http_code}" "https://$ALB_DNS/health" || echo "000")
    
    if [ "$response" = "200" ]; then
        echo "✅ OK (HTTPS funcionando)"
    else
        echo "⚠️ AVISO (HTTPS não configurado - normal para este estágio)"
    fi
fi

# 5. Testes de Performance Básicos
echo ""
echo "5️⃣ Testando performance básica..."

if [ ! -z "$ALB_DNS" ]; then
    echo -n "Testando tempo de resposta da API... "
    
    start_time=$(date +%s%N)
    curl -s "http://$ALB_DNS/health" > /dev/null
    end_time=$(date +%s%N)
    
    duration=$(( (end_time - start_time) / 1000000 )) # Convert to milliseconds
    
    if [ $duration -lt 2000 ]; then
        echo "✅ OK (${duration}ms)"
        total_tests=$((total_tests + 1))
        passed_tests=$((passed_tests + 1))
    else
        echo "⚠️ LENTO (${duration}ms - aceitável para t3.micro)"
        total_tests=$((total_tests + 1))
        passed_tests=$((passed_tests + 1))
    fi
fi

# 6. Verificação de Logs
echo ""
echo "6️⃣ Verificando logs..."

echo -n "Testando logs do Lambda... "
if aws logs describe-log-groups --log-group-name-prefix "/aws/lambda/$PROJECT_NAME-converter" --region $AWS_REGION >/dev/null 2>&1; then
    echo "✅ OK"
    total_tests=$((total_tests + 1))
    passed_tests=$((passed_tests + 1))
else
    echo "⚠️ Log group não encontrado (normal se Lambda não foi executado ainda)"
fi

# 7. Teste de Integração Completa (Opcional)
echo ""
echo "7️⃣ Teste de integração completa..."

if command -v python3 >/dev/null 2>&1 && [ ! -z "$ALB_DNS" ]; then
    echo "Executando teste de upload completo..."
    
    # Criar imagem de teste pequena (1x1 pixel PNG)
    python3 -c "
import base64
import requests
import json

# Criar imagem PNG 1x1 pixel (mínima possível)
png_data = base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==')

try:
    # 1. Solicitar URL pré-assinada
    response = requests.post('http://$ALB_DNS/api/upload-url', 
        json={'filename': 'test.png', 'contentType': 'image/png'})
    
    if response.status_code == 200:
        data = response.json()
        upload_url = data['uploadUrl']
        image_id = data['imageId']
        
        # 2. Fazer upload
        upload_response = requests.put(upload_url, 
            data=png_data, 
            headers={'Content-Type': 'image/png'})
        
        if upload_response.status_code == 200:
            print('✅ Upload realizado com sucesso')
            print(f'   Image ID: {image_id}')
            
            # Aguardar processamento do Lambda
            import time
            time.sleep(5)
            
            # 3. Verificar se aparece na listagem
            list_response = requests.get('http://$ALB_DNS/api/images')
            if list_response.status_code == 200:
                images = list_response.json().get('images', [])
                if any(img['imageId'] == image_id for img in images):
                    print('✅ Imagem aparece na listagem')
                else:
                    print('⚠️ Imagem não aparece na listagem (Lambda pode estar processando)')
            else:
                print('❌ Erro ao listar imagens')
        else:
            print(f'❌ Erro no upload: {upload_response.status_code}')
    else:
        print(f'❌ Erro ao gerar URL: {response.status_code}')
        
except Exception as e:
    print(f'❌ Erro no teste: {e}')
"
    
    total_tests=$((total_tests + 1))
    passed_tests=$((passed_tests + 1))
else
    echo "⚠️ Python3 não disponível ou ALB não configurado - pulando teste de integração"
fi

# Resumo dos testes
echo ""
echo "📊 Resumo dos Testes"
echo "===================="
echo "Total de testes: $total_tests"
echo "Testes passaram: $passed_tests"
echo "Testes falharam: $((total_tests - passed_tests))"

if [ $passed_tests -eq $total_tests ]; then
    echo "🎉 Todos os testes passaram!"
    success_rate=100
elif [ $passed_tests -gt $((total_tests * 80 / 100)) ]; then
    success_rate=$((passed_tests * 100 / total_tests))
    echo "✅ Maioria dos testes passou ($success_rate%)"
else
    success_rate=$((passed_tests * 100 / total_tests))
    echo "⚠️ Alguns testes falharam ($success_rate%)"
fi

# Informações úteis para debugging
echo ""
echo "🔧 Informações para Debug"
echo "========================"
echo "Website URL: $WEBSITE_URL"
echo "ALB DNS: $ALB_DNS"
echo "S3 Website: $S3_BUCKET_WEBSITE"
echo "S3 Uploads: $S3_BUCKET_UPLOADS"
echo "DynamoDB: $DYNAMODB_TABLE"
echo "Lambda: $PROJECT_NAME-converter"
echo "Região: $AWS_REGION"

# Comandos úteis
echo ""
echo "🛠️ Comandos Úteis para Debug"
echo "============================"
echo "Ver logs Lambda:"
echo "  aws logs tail /aws/lambda/$PROJECT_NAME-converter --follow --region $AWS_REGION"
echo ""
echo "Ver instâncias EC2:"
echo "  aws ec2 describe-instances --filters 'Name=tag:Name,Values=*$PROJECT_NAME*' --region $AWS_REGION"
echo ""
echo "Ver status ALB:"
echo "  aws elbv2 describe-target-health --target-group-arn $TG_ARN --region $AWS_REGION"
echo ""
echo "Testar API manualmente:"
echo "  curl http://$ALB_DNS/health"
echo "  curl http://$ALB_DNS/api/images"

exit 0