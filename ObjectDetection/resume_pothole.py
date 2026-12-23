from ultralytics import YOLO

# Load the last saved training checkpoint
model = YOLO(
    r"runs\detect\ObjectDetection\runs\pothole_yolo26n\weights\last.pt"
)

# Resume the interrupted training
results = model.train(resume=True)
