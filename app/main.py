"""
Image Classification Service
-----------------------------
FastAPI app that classifies images using a pretrained ResNet-50 model.
Input: image file (multipart upload or from local folder)
Output: JSON with predicted class number and top-5 predictions
"""

import io
import json
import os
from pathlib import Path

import torch
import torchvision.transforms as transforms
from fastapi import FastAPI, File, UploadFile, HTTPException
from fastapi.responses import JSONResponse
from PIL import Image
from torchvision import models

app = FastAPI(
    title="Image Classification Service",
    description="Classify images using ResNet-50 pretrained on ImageNet",
    version="1.0.0",
)

# ---------------------------------------------------------------------------
# Model setup
# ---------------------------------------------------------------------------
device = torch.device("cuda" if torch.cuda.is_available() else "cpu")

model = models.resnet50(weights=models.ResNet50_Weights.IMAGENET1K_V2)
model.to(device)
model.eval()

# ImageNet preprocessing pipeline
preprocess = transforms.Compose(
    [
        transforms.Resize(256),
        transforms.CenterCrop(224),
        transforms.ToTensor(),
        transforms.Normalize(
            mean=[0.485, 0.456, 0.406],
            std=[0.229, 0.224, 0.225],
        ),
    ]
)

# Load ImageNet class index mapping (class_idx -> [id, label])
# Download once: https://storage.googleapis.com/download.tensorflow.org/data/imagenet_class_index.json
LABELS_PATH = Path(__file__).parent / "imagenet_class_index.json"
if LABELS_PATH.exists():
    with open(LABELS_PATH) as f:
        class_index = json.load(f)  # {"0": ["n01440764", "tench"], ...}
else:
    class_index = None  # Will return numeric indices only


def _label_for(class_id: int) -> str:
    """Return human-readable label if the mapping file is available."""
    if class_index is not None:
        return class_index.get(str(class_id), [str(class_id), str(class_id)])[1]
    return str(class_id)


def classify_image(image: Image.Image) -> dict:
    """
    Run inference on a single PIL Image.

    Returns
    -------
    dict with:
        predicted_class : int   – ImageNet class number (0-999)
        predicted_label : str   – human-readable label
        confidence      : float – softmax probability of top prediction
        top_5           : list  – top 5 predictions [{class, label, confidence}]
    """
    img_tensor = preprocess(image).unsqueeze(0).to(device)

    with torch.no_grad():
        outputs = model(img_tensor)
        probabilities = torch.nn.functional.softmax(outputs[0], dim=0)

    top5_prob, top5_idx = torch.topk(probabilities, 5)

    top_5 = [
        {
            "class": int(idx),
            "label": _label_for(int(idx)),
            "confidence": round(float(prob), 4),
        }
        for prob, idx in zip(top5_prob, top5_idx)
    ]

    return {
        "predicted_class": top_5[0]["class"],
        "predicted_label": top_5[0]["label"],
        "confidence": top_5[0]["confidence"],
        "top_5": top_5,
    }


# ---------------------------------------------------------------------------
# API endpoints
# ---------------------------------------------------------------------------


@app.post("/classify")
async def classify_upload(file: UploadFile = File(...)):
    """
    Upload an image and get classification results.

    **Request**: multipart/form-data with key `file`
    **Response**: JSON with predicted class number and confidence
    """
    if not file.content_type or not file.content_type.startswith("image/"):
        raise HTTPException(status_code=400, detail="Uploaded file is not an image")

    try:
        contents = await file.read()
        image = Image.open(io.BytesIO(contents)).convert("RGB")
    except Exception:
        raise HTTPException(status_code=400, detail="Could not read image file")

    result = classify_image(image)
    result["filename"] = file.filename
    return JSONResponse(content=result)


@app.get("/classify/local/{image_name}")
def classify_local(image_name: str):
    """
    Classify an image that already exists in the same folder as this source code.

    Example: GET /classify/local/cat.jpg
    """
    image_path = Path(__file__).parent / image_name

    if not image_path.exists():
        raise HTTPException(
            status_code=404,
            detail=f"Image '{image_name}' not found in {Path(__file__).parent}",
        )

    try:
        image = Image.open(image_path).convert("RGB")
    except Exception:
        raise HTTPException(status_code=400, detail="Could not open image file")

    result = classify_image(image)
    result["filename"] = image_name
    return JSONResponse(content=result)


@app.get("/health")
def health():
    return {"status": "healthy"}


@app.get("/ready")
def ready():
    """Returns 200 only when the model is loaded and GPU (if any) is available."""
    gpu_available = torch.cuda.is_available()
    return {
        "status": "ready",
        "device": str(device),
        "gpu_available": gpu_available,
    }
