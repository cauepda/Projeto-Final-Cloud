#!/bin/bash

# Deploy da função Lambda
set -e

# Carregar configurações
source infrastructure/config.env

echo "⚡ Fazendo deploy da função Lambda..."

# Criar pacote da função Lambda
cd lambda-function
zip -r ../lambda-deployment.zip . -x "*.pyc" "__pycache__/*"
cd ..

# Criar função Lambda
aws lambda create-function \
    --function-name $PROJECT_NAME-converter \
    --runtime python3.9 \
    --role $LAMBDA_ROLE_ARN \
    --handler lambda_function.lambda_handler \
    --zip-file fileb://lambda-deployment.zip \
    --timeout 30 \
    --memory-size 256 \
    --environment Variables="{DYNAMODB_TABLE=$DYNAMODB_TABLE}" \
    --region $AWS_REGION

# Aguardar função ficar ativa
aws lambda wait function-active --function-name $PROJECT_NAME-converter --region $AWS_REGION

# Configurar trigger S3
aws lambda add-permission \
    --function-name $PROJECT_NAME-converter \
    --principal s3.amazonaws.com \
    --action lambda:InvokeFunction \
    --statement-id s3-trigger \
    --source-arn arn:aws:s3:::$S3_BUCKET_UPLOADS \
    --region $AWS_REGION

# Configurar notificação S3 para Lambda
cat > s3-notification.json << EOF
{
    "LambdaConfigurations": [
        {
            "Id": "ObjectCreatedEvents",
            "LambdaFunctionArn": "arn:aws:lambda:$AWS_REGION:$(aws sts get-caller-identity --query Account --output text):function:$PROJECT_NAME-converter",
            "Events": ["s3:ObjectCreated:*"],
            "Filter": {
                "Key": {
                    "FilterRules": [
                        {
                            "Name": "prefix",
                            "Value": "uploads/"
                        }
                    ]
                }
            }
        }
    ]
}
EOF

aws s3api put-bucket-notification-configuration \
    --bucket $S3_BUCKET_UPLOADS \
    --notification-configuration file://s3-notification.json

# Limpar arquivos temporários
rm lambda-deployment.zip s3-notification.json

echo "✅ Função Lambda deployada com sucesso!"
echo "📋 Nome: $PROJECT_NAME-converter"