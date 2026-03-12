# Image Classification API — Local Setup & Testing Guide

Run the FastAPI image classification service on your local machine and test it via Swagger UI, Postman, or cURL — no Azure or Kubernetes required.

---

## Prerequisites

- **Python 3.9+** installed ([download](https://www.python.org/downloads/))
- **pip** package manager (comes with Python)
- **Git** (to clone the repo)

> **Optional**: If you have an NVIDIA GPU and want GPU-accelerated inference, install [CUDA 12.1+](https://developer.nvidia.com/cuda-downloads) and the appropriate NVIDIA drivers. The app falls back to CPU automatically if no GPU is detected.

---

## Quick Start

### 1. Clone the repo and navigate to the project

```bash
git clone https://github.com/<your-org>/imgclassify.git
cd imgclassify
```

### 2. Create a virtual environment (recommended)

```bash
python -m venv venv

# Linux / macOS
source venv/bin/activate

# Windows
venv\Scripts\activate
```

### 3. Install dependencies

**CPU only (default):**

```bash
pip install -r app/requirements.txt
```

**GPU (NVIDIA CUDA 12.1):**

```bash
pip install torch torchvision --index-url https://download.pytorch.org/whl/cu121
pip install fastapi uvicorn[standard] Pillow python-multipart
```

### 4. Download ImageNet labels (optional but recommended)

```bash
curl -sL -o app/imagenet_class_index.json \
  https://storage.googleapis.com/download.tensorflow.org/data/imagenet_class_index.json
```

Without this file the API still works, but predictions will return numeric class IDs instead of human-readable labels like `tabby_cat`.

### 5. (Optional) Drop a test image in the app folder

Place any `.jpg` or `.png` file (e.g., `cat.jpg`) inside the `app/` directory to test the local file endpoint.

```bash
cp ~/Downloads/cat.jpg app/
```

### 6. Start the server

```bash
cd app
uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```

You should see:

```
INFO:     Uvicorn running on http://0.0.0.0:8000 (Press CTRL+C to quit)
INFO:     Started reloader process [12345]
```

> **First run note**: ResNet-50 model weights (~98 MB) are downloaded once and cached in `~/.cache/torch`. This may take a minute on the first startup.

---

## Testing the API

### Option 1 — Swagger UI (easiest, no tools needed)

1. Open your browser to **[http://localhost:8000/docs](http://localhost:8000/docs)**
2. You'll see the auto-generated interactive API docs
3. Expand **POST /classify** → click **Try it out**
4. Click **Choose File**, select an image, then hit **Execute**
5. The response appears below with the predicted class number and label

Alternatively, the ReDoc UI is available at [http://localhost:8000/redoc](http://localhost:8000/redoc).

### Option 2 — Postman

1. Open Postman and create a new **POST** request
2. Set the URL to `http://localhost:8000/classify`
3. Go to **Body** tab → select **form-data**
4. Add a row:
   - **Key**: `file` (change the type dropdown from Text to **File**)
   - **Value**: pick an image from your machine
5. Click **Send**

### Option 3 — cURL

```bash
# Upload an image for classification
curl -X POST http://localhost:8000/classify \
  -F "file=@cat.jpg"

# Classify an image already in the app/ folder
curl http://localhost:8000/classify/local/cat.jpg

# Health check
curl http://localhost:8000/health

# Readiness check (confirms model is loaded)
curl http://localhost:8000/ready
```

---

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/classify` | Upload an image file and get classification results |
| `GET` | `/classify/local/{image_name}` | Classify an image already in the `app/` folder |
| `GET` | `/health` | Liveness check — returns `{"status": "healthy"}` |
| `GET` | `/ready` | Readiness check — confirms model loaded and shows device |
| `GET` | `/docs` | Swagger UI (interactive API docs) |
| `GET` | `/redoc` | ReDoc UI (alternative API docs) |

---

## Example Response

```json
{
  "predicted_class": 281,
  "predicted_label": "tabby_cat",
  "confidence": 0.9432,
  "top_5": [
    { "class": 281, "label": "tabby_cat", "confidence": 0.9432 },
    { "class": 282, "label": "tiger_cat", "confidence": 0.0312 },
    { "class": 285, "label": "Egyptian_cat", "confidence": 0.0089 },
    { "class": 287, "label": "lynx", "confidence": 0.0041 },
    { "class": 283, "label": "Persian_cat", "confidence": 0.0027 }
  ],
  "filename": "cat.jpg"
}
```

---

## Troubleshooting

| Problem | Solution |
|---------|----------|
| `ModuleNotFoundError: No module named 'torch'` | Run `pip install -r app/requirements.txt` inside your virtual environment |
| Model download hangs or is slow | First run downloads ~98 MB of weights. Check your internet connection and wait |
| `Address already in use` (port 8000) | Either stop the other process on 8000 or use a different port: `--port 8001` |
| Labels show numbers instead of names | Download `imagenet_class_index.json` (see step 4 above) |
| `CUDA not available` warning | This is fine — inference runs on CPU. For GPU, install the CUDA torch variant |
| Image upload returns 400 error | Ensure the file is a valid image (`.jpg`, `.png`, `.jpeg`, `.webp`) |
| `/classify/local/cat.jpg` returns 404 | The image must be in the same directory as `main.py` (the `app/` folder) |

---

## Stopping the Server

Press `Ctrl+C` in the terminal where uvicorn is running, then deactivate the virtual environment:

```bash
deactivate
```

---

## Next Steps

Once you've confirmed the API works locally, proceed with the full AKS deployment. See **`claude.md`** for the complete deployment plan and **`setup-azure.sh`** to provision Azure infrastructure.
