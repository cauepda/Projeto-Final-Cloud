import json
import base64
import boto3
import uuid
from datetime import datetime
from urllib.parse import unquote_plus
import logging

# Configurar logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Clientes AWS
s3_client = boto3.client('s3')
dynamodb = boto3.resource('dynamodb')

# Configurações
DYNAMODB_TABLE = 'demays-infra-images'
MAX_CHUNK_SIZE = 350000  # ~350KB para ficar abaixo do limite de 400KB do DynamoDB

def lambda_handler(event, context):
    """
    Função Lambda acionada por eventos S3 ObjectCreated
    Converte imagem para Base64 e armazena no DynamoDB
    """
    
    try:
        # Parse do evento S3
        for record in event['Records']:
            bucket = record['s3']['bucket']['name']
            key = unquote_plus(record['s3']['object']['key'])
            
            logger.info(f"Processing object: s3://{bucket}/{key}")
            
            # Extrair imageId do path (images/{imageId}/{filename})
            path_parts = key.split('/')
            if len(path_parts) < 3 or path_parts[0] != 'images':
                logger.warning(f"Invalid key format: {key}")
                continue
                
            image_id = path_parts[1]
            filename = path_parts[2]
            
            # Processar a imagem
            process_image(bucket, key, image_id, filename)
            
        return {
            'statusCode': 200,
            'body': json.dumps('Images processed successfully')
        }
        
    except Exception as e:
        logger.error(f"Error processing event: {str(e)}")
        return {
            'statusCode': 500,
            'body': json.dumps(f'Error: {str(e)}')
        }

def process_image(bucket, key, image_id, filename):
    """Processa uma imagem individual"""
    
    try:
        # Obter metadados do objeto S3
        response = s3_client.head_object(Bucket=bucket, Key=key)
        content_type = response.get('ContentType', 'image/jpeg')
        content_length = response.get('ContentLength', 0)
        last_modified = response.get('LastModified')
        
        logger.info(f"Image metadata - ID: {image_id}, Size: {content_length}, Type: {content_type}")
        
        # Validar tipo de arquivo
        if not content_type.startswith('image/'):
            logger.warning(f"Skipping non-image file: {content_type}")
            return
            
        # Validar tamanho (máx 10MB)
        if content_length > 10 * 1024 * 1024:
            logger.warning(f"File too large: {content_length} bytes")
            return
            
        # Baixar o arquivo do S3
        obj_response = s3_client.get_object(Bucket=bucket, Key=key)
        image_data = obj_response['Body'].read()
        
        # Converter para Base64
        base64_data = base64.b64encode(image_data).decode('utf-8')
        base64_size = len(base64_data)
        
        logger.info(f"Base64 conversion complete - Original: {content_length} bytes, Base64: {base64_size} chars")
        
        # Calcular número de chunks necessários
        total_chunks = (base64_size + MAX_CHUNK_SIZE - 1) // MAX_CHUNK_SIZE
        
        # Preparar dados para DynamoDB
        table = dynamodb.Table(DYNAMODB_TABLE)
        upload_date = datetime.utcnow().isoformat()
        
        # Salvar metadados
        metadata_item = {
            'imageId': image_id,
            'chunkIndex': 'META',
            'filename': filename,
            'contentType': content_type,
            'sizeBytes': content_length,
            'base64Size': base64_size,
            'totalChunks': total_chunks,
            'uploadDate': upload_date,
            's3Bucket': bucket,
            's3Key': key
        }
        
        table.put_item(Item=metadata_item)
        logger.info(f"Metadata saved for image {image_id}")
        
        # Salvar chunks de Base64
        for i in range(total_chunks):
            start_idx = i * MAX_CHUNK_SIZE
            end_idx = min((i + 1) * MAX_CHUNK_SIZE, base64_size)
            chunk_data = base64_data[start_idx:end_idx]
            
            chunk_item = {
                'imageId': image_id,
                'chunkIndex': str(i),  # "0", "1", "2", etc.
                'base64Data': chunk_data,
                'chunkSize': len(chunk_data),
                'filename': filename,
                'sizeBytes': content_length,
                'totalChunks': total_chunks
            }
            
            table.put_item(Item=chunk_item)
            
        logger.info(f"Image {image_id} processed successfully - {total_chunks} chunks saved")
        
        # Log detalhado para auditoria
        logger.info(f"AUDIT LOG - ImageId: {image_id}, Filename: {filename}, "
                   f"OriginalSize: {content_length}, Base64Size: {base64_size}, "
                   f"TotalChunks: {total_chunks}, ContentType: {content_type}")
        
    except Exception as e:
        logger.error(f"Error processing image {image_id}: {str(e)}")
        raise

def validate_image_type(content_type):
    """Valida se o tipo de conteúdo é uma imagem suportada"""
    supported_types = [
        'image/jpeg',
        'image/jpg', 
        'image/png',
        'image/gif',
        'image/webp'
    ]
    return content_type.lower() in supported_types