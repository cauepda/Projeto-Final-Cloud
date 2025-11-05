#!/bin/bash

# Deploy do site estático no S3
set -e

# Carregar configurações
if [ ! -f "infrastructure/config.env" ]; then
    echo "❌ Arquivo config.env não encontrado. Execute setup_aws.sh primeiro."
    exit 1
fi

source infrastructure/config.env

echo "🌐 Fazendo deploy do site estático..."
echo "Bucket: $S3_BUCKET_WEBSITE"

# Upload dos arquivos do site com ACL pública
aws s3 sync website/ s3://$S3_BUCKET_WEBSITE --delete --acl public-read --region $AWS_REGION

# Obter URL do site
WEBSITE_URL="http://$S3_BUCKET_WEBSITE.s3-website-$AWS_REGION.amazonaws.com"

echo "✅ Site estático deployado com sucesso!"
echo "🔗 URL: $WEBSITE_URL"

# Salvar URL no config
echo "WEBSITE_URL=$WEBSITE_URL" >> infrastructure/config.env