// Variáveis globais
let selectedFile = null;
let currentImages = [];

// Elementos DOM
const uploadArea = document.getElementById('uploadArea');
const fileInput = document.getElementById('fileInput');
const uploadBtn = document.getElementById('uploadBtn');
const uploadStatus = document.getElementById('uploadStatus');
const refreshBtn = document.getElementById('refreshBtn');
const imagesList = document.getElementById('imagesList');
const imageDetail = document.getElementById('imageDetail');

// Inicialização
document.addEventListener('DOMContentLoaded', function() {
    setupEventListeners();
    loadImages();
});

function setupEventListeners() {
    // Upload area events
    uploadArea.addEventListener('click', () => fileInput.click());
    uploadArea.addEventListener('dragover', handleDragOver);
    uploadArea.addEventListener('drop', handleDrop);
    uploadArea.addEventListener('dragleave', handleDragLeave);
    
    // File input change
    fileInput.addEventListener('change', handleFileSelect);
    
    // Upload button
    uploadBtn.addEventListener('click', handleUpload);
    
    // Refresh button
    refreshBtn.addEventListener('click', loadImages);
    
    // Copy button
    document.getElementById('copyBtn').addEventListener('click', copyBase64);
}

function handleDragOver(e) {
    e.preventDefault();
    uploadArea.classList.add('dragover');
}

function handleDragLeave(e) {
    e.preventDefault();
    uploadArea.classList.remove('dragover');
}

function handleDrop(e) {
    e.preventDefault();
    uploadArea.classList.remove('dragover');
    
    const files = e.dataTransfer.files;
    if (files.length > 0) {
        handleFileSelect({ target: { files: files } });
    }
}

function handleFileSelect(e) {
    const file = e.target.files[0];
    if (!file) return;
    
    // Validações
    if (!file.type.startsWith('image/')) {
        showStatus('Apenas arquivos de imagem são permitidos.', 'error');
        return;
    }
    
    if (file.size > 10 * 1024 * 1024) { // 10MB
        showStatus('Arquivo muito grande. Máximo 10MB.', 'error');
        return;
    }
    
    selectedFile = file;
    uploadBtn.disabled = false;
    
    // Atualizar UI
    const placeholder = uploadArea.querySelector('.upload-placeholder p');
    placeholder.textContent = `Arquivo selecionado: ${file.name}`;
    
    showStatus(`Arquivo "${file.name}" selecionado. Clique em "Fazer Upload" para enviar.`, 'info');
}

async function handleUpload() {
    if (!selectedFile) return;
    
    uploadBtn.disabled = true;
    showStatus('Gerando URL de upload...', 'info');
    
    try {
        // 1. Solicitar URL pré-assinada
        const urlResponse = await fetch('/api/upload-url', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json'
            },
            body: JSON.stringify({
                filename: selectedFile.name,
                contentType: selectedFile.type
            })
        });
        
        if (!urlResponse.ok) {
            throw new Error('Erro ao gerar URL de upload');
        }
        
        const urlData = await urlResponse.json();
        
        // 2. Fazer upload para S3
        showStatus('Enviando arquivo...', 'info');
        
        const uploadResponse = await fetch(urlData.uploadUrl, {
            method: 'PUT',
            headers: {
                'Content-Type': selectedFile.type
            },
            body: selectedFile
        });
        
        if (!uploadResponse.ok) {
            throw new Error('Erro no upload do arquivo');
        }
        
        showStatus(`Upload concluído! ID da imagem: ${urlData.imageId}`, 'success');
        
        // Reset form
        selectedFile = null;
        fileInput.value = '';
        uploadBtn.disabled = true;
        const placeholder = uploadArea.querySelector('.upload-placeholder p');
        placeholder.textContent = 'Clique aqui ou arraste uma imagem';
        
        // Recarregar lista após 2 segundos (tempo para Lambda processar)
        setTimeout(() => {
            loadImages();
        }, 2000);
        
    } catch (error) {
        console.error('Upload error:', error);
        showStatus(`Erro no upload: ${error.message}`, 'error');
        uploadBtn.disabled = false;
    }
}

async function loadImages() {
    try {
        showStatus('Carregando imagens...', 'info');
        
        const response = await fetch('/api/images');
        if (!response.ok) {
            throw new Error('Erro ao carregar imagens');
        }
        
        const data = await response.json();
        currentImages = data.images;
        
        displayImages(currentImages);
        
        if (currentImages.length === 0) {
            showStatus('Nenhuma imagem encontrada. Faça upload de uma imagem!', 'info');
        } else {
            hideStatus();
        }
        
    } catch (error) {
        console.error('Load images error:', error);
        showStatus(`Erro ao carregar imagens: ${error.message}`, 'error');
        imagesList.innerHTML = '<p>Erro ao carregar imagens.</p>';
    }
}

function displayImages(images) {
    if (images.length === 0) {
        imagesList.innerHTML = '<p>Nenhuma imagem encontrada.</p>';
        return;
    }
    
    const html = images.map(image => `
        <div class="image-card" onclick="showImageDetail('${image.imageId}')">
            <h4>${image.filename}</h4>
            <p><strong>ID:</strong> ${image.imageId}</p>
            <p><strong>Tipo:</strong> ${image.contentType}</p>
            <p><strong>Tamanho:</strong> ${formatBytes(image.sizeBytes)}</p>
            <p><strong>Upload:</strong> ${formatDate(image.uploadDate)}</p>
            <p><strong>Chunks:</strong> ${image.totalChunks}</p>
        </div>
    `).join('');
    
    imagesList.innerHTML = html;
}

async function showImageDetail(imageId) {
    try {
        showStatus('Carregando detalhes da imagem...', 'info');
        
        const response = await fetch(`/api/images/${imageId}`);
        if (!response.ok) {
            throw new Error('Erro ao carregar detalhes da imagem');
        }
        
        const image = await response.json();
        
        // Preencher detalhes
        document.getElementById('detailFilename').textContent = image.filename;
        document.getElementById('detailId').textContent = image.imageId;
        document.getElementById('detailType').textContent = image.contentType;
        document.getElementById('detailSize').textContent = formatBytes(image.sizeBytes);
        document.getElementById('detailChunks').textContent = image.totalChunks;
        
        // Base64 data
        const base64Output = document.getElementById('base64Output');
        base64Output.value = image.base64Data;
        
        // Preview image
        const previewImage = document.getElementById('previewImage');
        previewImage.src = `data:${image.contentType};base64,${image.base64Data}`;
        
        // Mostrar seção de detalhes
        imageDetail.style.display = 'block';
        imageDetail.scrollIntoView({ behavior: 'smooth' });
        
        hideStatus();
        
        // Log no console (requisito da rubrica)
        console.log('=== IMAGEM CARREGADA ===');
        console.log('ID:', image.imageId);
        console.log('Filename:', image.filename);
        console.log('Content-Type:', image.contentType);
        console.log('Size:', formatBytes(image.sizeBytes));
        console.log('Total Chunks:', image.totalChunks);
        console.log('Base64 Length:', image.base64Data.length);
        console.log('Base64 Data:', image.base64Data.substring(0, 100) + '...');
        
    } catch (error) {
        console.error('Show image detail error:', error);
        showStatus(`Erro ao carregar detalhes: ${error.message}`, 'error');
    }
}

function copyBase64() {
    const base64Output = document.getElementById('base64Output');
    base64Output.select();
    document.execCommand('copy');
    showStatus('Base64 copiado para a área de transferência!', 'success');
}

function showStatus(message, type) {
    uploadStatus.textContent = message;
    uploadStatus.className = `status-message ${type}`;
    uploadStatus.style.display = 'block';
}

function hideStatus() {
    uploadStatus.style.display = 'none';
}

function formatBytes(bytes) {
    if (bytes === 0) return '0 Bytes';
    const k = 1024;
    const sizes = ['Bytes', 'KB', 'MB', 'GB'];
    const i = Math.floor(Math.log(bytes) / Math.log(k));
    return parseFloat((bytes / Math.pow(k, i)).toFixed(2)) + ' ' + sizes[i];
}

function formatDate(dateString) {
    if (!dateString) return 'N/A';
    return new Date(dateString).toLocaleString('pt-BR');
}