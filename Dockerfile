# ---------------------------------------------------------------------------
# Dockerfile — Image Classification Service (GPU)
# Base: NVIDIA CUDA 12.1 runtime on Ubuntu 22.04
# ---------------------------------------------------------------------------

FROM nvidia/cuda:12.1.0-runtime-ubuntu22.04

# Prevent interactive prompts during apt install
ENV DEBIAN_FRONTEND=noninteractive

# System dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 \
    python3-pip \
    python3-dev \
    curl \
    && rm -rf /var/lib/apt/lists/*

# Set python3 as default
RUN ln -sf /usr/bin/python3 /usr/bin/python

# Working directory
WORKDIR /app

# Install Python dependencies first (layer caching)
COPY app/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application code
COPY app/ .

# Download ImageNet class index at build time so it's baked into the image
RUN curl -sL -o imagenet_class_index.json \
    https://storage.googleapis.com/download.tensorflow.org/data/imagenet_class_index.json

# Pre-download ResNet-50 weights at build time to avoid cold-start delay
RUN python -c "from torchvision import models; models.resnet50(weights=models.ResNet50_Weights.IMAGENET1K_V2)"

# Expose FastAPI port
EXPOSE 8000

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD curl -f http://localhost:8000/health || exit 1

# Run the server
CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000", "--workers", "1"]
