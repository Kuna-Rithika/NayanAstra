from ultralytics import YOLO

# Load pretrained YOLO26n model
model = YOLO("yolo26n.pt")

# Train on BharatPotHole dataset
results = model.train(
    data="ObjectDetection/dataset/BharatPotHole/data.yaml",
    epochs=30,
    imgsz=640,
    batch=8,
    device="cpu",
    workers=2,
    project="ObjectDetection/runs",
    name="pothole_yolo26n",
    exist_ok=True
)
