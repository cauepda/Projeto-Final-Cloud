#!/usr/bin/env python3
import os
import json
import uuid
from datetime import datetime
from flask import Flask, jsonify, request, render_template_string
from flask_cors import CORS
import boto3

app = Flask(__name__)
CORS(app)

# Configurações AWS
S3_BUCKET = os.environ.get('S3_BUCKET', 'demays-infra-uploads-1762369302')
DYNAMODB_TABLE = os.environ.get('DYNAMODB_TABLE', 'demays-infra-images')
AWS_REGION = os.environ.get('AWS_REGION', 'us-east-1')

# Clientes AWS
s3_client = boto3.client('s3', region_name=AWS_REGION)
dynamodb = boto3.resource('dynamodb', region_name=AWS_REGION)

@app.route('/')
def index():
    return render_template_string('''
    <!DOCTYPE html>
    <html lang="pt-BR">
    <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>Área de Clientes - Demay's Infra Company</title>
        <style>
            * { margin: 0; padding: 0; box-sizing: border-box; }
            body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; line-height: 1.6; color: #333; background-color: #f8f9fa; }
            header { background: linear-gradient(135deg, #667eea 0%, #764ba2 100%); color: white; padding: 1rem 0; box-shadow: 0 2px 10px rgba(0,0,0,0.1); }
            nav { max-width: 1200px; margin: 0 auto; display: flex; justify-content: space-between; align-items: center; padding: 0 2rem; }
            .logo h1 { font-size: 1.8rem; font-weight: 700; }
            .nav-links { display: flex; list-style: none; gap: 2rem; }
            .nav-links a { color: white; text-decoration: none; font-weight: 500; transition: opacity 0.3s ease; }
            .nav-links a:hover { opacity: 0.8; text-decoration: underline; }
            main { max-width: 1200px; margin: 0 auto; padding: 2rem; min-height: calc(100vh - 140px); }
            .section { background: white; padding: 2rem; border-radius: 10px; box-shadow: 0 4px 15px rgba(0,0,0,0.1); margin-bottom: 2rem; }
            .section h2 { color: #667eea; margin-bottom: 1.5rem; font-size: 1.8rem; }
            button { background: linear-gradient(135deg, #667eea 0%, #764ba2 100%); color: white; padding: 12px 24px; border: none; border-radius: 5px; cursor: pointer; font-weight: 600; transition: transform 0.3s ease, box-shadow 0.3s ease; }
            button:hover { transform: translateY(-2px); box-shadow: 0 6px 20px rgba(102, 126, 234, 0.4); }
            .upload-area { border: 2px dashed #ddd; padding: 2rem; text-align: center; border-radius: 8px; margin: 1rem 0; transition: border-color 0.3s ease; cursor: pointer; }
            .upload-area:hover { border-color: #667eea; background-color: #f8f9ff; }
            .result-box { margin-top: 1rem; padding: 1rem; background: #f8f9fa; border-radius: 8px; border-left: 4px solid #667eea; }
            .image-item { border: 1px solid #e9ecef; padding: 1.5rem; margin: 1rem 0; border-radius: 8px; background: #f8f9fa; }
            .image-item strong { color: #667eea; }
            footer { background: #333; color: white; text-align: center; padding: 1rem; margin-top: 2rem; }
            @media (max-width: 768px) { nav { flex-direction: column; gap: 1rem; } .nav-links { gap: 1rem; } main { padding: 1rem; } }
        </style>
    </head>
    <body>
        <header>
            <nav>
                <div class="logo">
                    <h1>Demay's Infra Company</h1>
                </div>
                <ul class="nav-links">
                    <li><a href="http://demays-infra-website-1762369302.s3-website-us-east-1.amazonaws.com/index.html">Home</a></li>
                    <li><a href="http://demays-infra-website-1762369302.s3-website-us-east-1.amazonaws.com/empresa.html">Empresa</a></li>
                    <li><a href="http://demays-infra-website-1762369302.s3-website-us-east-1.amazonaws.com/grupo.html">Grupo</a></li>
                    <li><a href="http://demays-infra-website-1762369302.s3-website-us-east-1.amazonaws.com/clientes.html">Área de Clientes</a></li>
                </ul>
            </nav>
        </header>
        
        <main>
            <div class="section">
                <h2>🖼️ Upload de Imagem</h2>
                <div class="upload-area" onclick="document.getElementById('fileInput').click()">
                    <input type="file" id="fileInput" accept="image/*" style="display: none;">
                    <p><strong>📁 Clique aqui para selecionar uma imagem</strong></p>
                    <small>Formatos suportados: JPEG, PNG, GIF, WebP (máx. 10MB)</small>
                </div>
                <button onclick="uploadImage()">🚀 Fazer Upload</button>
                <div id="uploadResult"></div>
            </div>
            
            <div class="section">
                <h2>📋 Suas Imagens</h2>
                <button onclick="loadImages()">🔄 Atualizar Lista</button>
                <div id="imagesList"></div>
            </div>
            
            <div class="section">
                <h2>🔧 Teste da API</h2>
                <button onclick="testUpload()">⚡ Gerar URL de Teste</button>
                <div id="result" class="result-box" style="display: none;"></div>
            </div>
        </main>
        
        <footer>
            <p>&copy; 2025 Demay's Infra Company. Todos os direitos reservados.</p>
        </footer>
        
        <script>
        let selectedFile = null;
        
        document.getElementById('fileInput').addEventListener('change', function(e) {
            selectedFile = e.target.files[0];
            if (selectedFile) {
                document.querySelector('.upload-area p').innerHTML = '<strong>📁 Arquivo selecionado: ' + selectedFile.name + '</strong>';
            }
        });
        
        async function uploadImage() {
            if (!selectedFile) {
                alert('Selecione uma imagem primeiro!');
                return;
            }
            
            try {
                const urlResponse = await fetch('/api/upload-url', {
                    method: 'POST',
                    headers: {'Content-Type': 'application/json'},
                    body: JSON.stringify({
                        filename: selectedFile.name,
                        contentType: selectedFile.type
                    })
                });
                
                const urlData = await urlResponse.json();
                
                if (urlData.error) {
                    document.getElementById('uploadResult').innerHTML = '<div class="result-box" style="border-left-color: #dc3545;"><p style="color: #dc3545;">❌ Erro: ' + urlData.error + '</p></div>';
                    return;
                }
                
                const uploadResponse = await fetch(urlData.uploadUrl, {
                    method: 'PUT',
                    headers: {'Content-Type': selectedFile.type},
                    body: selectedFile
                });
                
                if (uploadResponse.ok) {
                    document.getElementById('uploadResult').innerHTML = '<div class="result-box" style="border-left-color: #28a745;"><p style="color: #28a745;">✅ Upload realizado com sucesso!<br><strong>ID:</strong> ' + urlData.imageId + '</p></div>';
                    setTimeout(loadImages, 3000);
                } else {
                    document.getElementById('uploadResult').innerHTML = '<div class="result-box" style="border-left-color: #dc3545;"><p style="color: #dc3545;">❌ Erro no upload</p></div>';
                }
                
            } catch (e) {
                document.getElementById('uploadResult').innerHTML = '<div class="result-box" style="border-left-color: #dc3545;"><p style="color: #dc3545;">❌ Erro: ' + e.message + '</p></div>';
            }
        }
        
        async function loadImages() {
            try {
                const response = await fetch('/api/images');
                const data = await response.json();
                
                let html = '<h3 style="color: #667eea; margin-bottom: 1rem;">📊 Imagens Processadas (' + data.images.length + '):</h3>';
                
                if (data.images.length === 0) {
                    html += '<div class="result-box"><p>📭 Nenhuma imagem encontrada. Faça seu primeiro upload!</p></div>';
                } else {
                    data.images.forEach(function(img) {
                        html += '<div class="image-item">';
                        html += '<strong>🆔 ID:</strong> ' + (img.imageId || 'N/A') + '<br>';
                        html += '<strong>📄 Filename:</strong> ' + (img.filename || 'N/A') + '<br>';
                        html += '<strong>📏 Size:</strong> ' + (img.sizeBytes || 'N/A') + ' bytes<br>';
                        html += '<strong>🧩 Chunks:</strong> ' + (img.totalChunks || 'N/A') + '<br>';
                        if (img.base64Data) {
                            html += '<strong>🔤 Base64:</strong> ' + img.base64Data.substring(0, 50) + '... (' + img.base64Data.length + ' chars)<br><br>';
                            html += '<button onclick="showBase64(' + "'" + img.imageId + "'" + ')" style="margin-top: 0.5rem;">👁️ Ver Base64 Completo</button>';
                        }
                        html += '</div>';
                    });
                }
                
                document.getElementById('imagesList').innerHTML = html;
                
            } catch (e) {
                document.getElementById('imagesList').innerHTML = '<div class="result-box" style="border-left-color: #dc3545;"><p style="color: #dc3545;">❌ Erro ao carregar imagens: ' + e.message + '</p></div>';
            }
        }
        
        async function showBase64(imageId) {
            try {
                const response = await fetch('/api/images/' + imageId);
                const data = await response.json();
                
                if (data.base64Data) {
                    console.log('=== BASE64 DA IMAGEM ===');
                    console.log('ID:', imageId);
                    console.log('Base64:', data.base64Data);
                    console.log('Tamanho:', data.base64Data.length, 'caracteres');
                    alert('Base64 exibido no console do navegador (F12)');
                } else {
                    alert('Base64 não encontrado para esta imagem');
                }
            } catch (e) {
                alert('Erro ao buscar Base64: ' + e.message);
            }
        }
        
        async function testUpload() {
            try {
                const response = await fetch('/api/upload-url', {
                    method: 'POST',
                    headers: {'Content-Type': 'application/json'},
                    body: JSON.stringify({filename: 'test.jpg', contentType: 'image/jpeg'})
                });
                const data = await response.json();
                document.getElementById('result').style.display = 'block';
                document.getElementById('result').innerHTML = '<h4 style="color: #667eea; margin-bottom: 1rem;">🔗 URL Pré-assinada Gerada:</h4><pre style="background: #f8f9fa; padding: 1rem; border-radius: 5px; overflow-x: auto;">' + JSON.stringify(data, null, 2) + '</pre>';
            } catch (e) {
                document.getElementById('result').style.display = 'block';
                document.getElementById('result').innerHTML = '<p style="color: #dc3545;">❌ Error: ' + e.message + '</p>';
            }
        }
        
        loadImages();
        </script>
    </body>
    </html>
    ''', timestamp=datetime.utcnow().isoformat())

@app.route('/health')
def health_check():
    return jsonify({
        'status': 'healthy',
        'timestamp': datetime.utcnow().isoformat(),
        'service': 'demays-client-area'
    }), 200

@app.route('/api/upload-url', methods=['POST'])
def generate_upload_url():
    try:
        data = request.get_json() or {}
        filename = data.get('filename', 'test.jpg')
        content_type = data.get('contentType', 'image/jpeg')
        
        if not content_type.startswith('image/'):
            return jsonify({'error': 'Apenas arquivos de imagem são permitidos'}), 400
        
        image_id = str(uuid.uuid4())
        key = f"images/{image_id}/{filename}"
        
        url = s3_client.generate_presigned_url(
            'put_object',
            Params={
                'Bucket': S3_BUCKET,
                'Key': key,
                'ContentType': content_type
            },
            ExpiresIn=300
        )
        
        return jsonify({
            'uploadUrl': url,
            'imageId': image_id,
            'key': key
        })
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500

@app.route('/api/images')
def list_images():
    try:
        table = dynamodb.Table(DYNAMODB_TABLE)
        response = table.scan()
        
        images = []
        for item in response.get('Items', []):
            if item.get('chunkIndex', '0') == '0':
                base64_data = item.get('base64Data', '')
                
                if item.get('totalChunks', 1) > 1:
                    all_chunks = []
                    for i in range(item.get('totalChunks', 1)):
                        chunk_response = table.get_item(
                            Key={'imageId': item['imageId'], 'chunkIndex': str(i)}
                        )
                        if 'Item' in chunk_response:
                            all_chunks.append(chunk_response['Item'].get('base64Data', ''))
                    base64_data = ''.join(all_chunks)
                
                images.append({
                    'imageId': item.get('imageId'),
                    'filename': item.get('filename'),
                    'sizeBytes': item.get('sizeBytes'),
                    'totalChunks': item.get('totalChunks', 1),
                    'base64Data': base64_data
                })
        
        return jsonify({'images': images})
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500

@app.route('/api/images/<image_id>')
def get_image(image_id):
    try:
        table = dynamodb.Table(DYNAMODB_TABLE)
        response = table.get_item(
            Key={'imageId': image_id, 'chunkIndex': '0'}
        )
        
        if 'Item' not in response:
            return jsonify({'error': 'Imagem não encontrada'}), 404
        
        item = response['Item']
        base64_data = item.get('base64Data', '')
        
        if item.get('totalChunks', 1) > 1:
            all_chunks = []
            for i in range(item.get('totalChunks', 1)):
                chunk_response = table.get_item(
                    Key={'imageId': image_id, 'chunkIndex': str(i)}
                )
                if 'Item' in chunk_response:
                    all_chunks.append(chunk_response['Item'].get('base64Data', ''))
            base64_data = ''.join(all_chunks)
        
        return jsonify({
            'imageId': image_id,
            'filename': item.get('filename'),
            'base64Data': base64_data
        })
        
    except Exception as e:
        return jsonify({'error': str(e)}), 500

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=False)