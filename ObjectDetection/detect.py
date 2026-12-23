from ultralytics import YOLO
import json

# Load YOLO26n
model = YOLO("yolo26n.pt")

# Correct image path
image_path = r"C:\IT Essentials-Rithika\Projects\NayanAstra\ObjectDetection\dataset\val2017\000000011149.jpg"

# Run detection
results = model.predict(
    source=image_path,
    save=True,
    conf=0.25
)

# Store detections
detections = []

for result in results:
    for box in result.boxes:
        class_id = int(box.cls[0])
        confidence = float(box.conf[0])
        object_name = model.names[class_id]

        x1, y1, x2, y2 = map(int, box.xyxy[0])

        detections.append({
            "class": object_name,
            "bbox": [x1, y1, x2, y2],
            "confidence": round(confidence, 2)
        })

# Prepare JSON output
output = {
    "frame_id": 1,
    "objects": detections
}

# Save JSON in ObjectDetection folder
with open("ObjectDetection/detections.json", "w") as file:
    json.dump(output, file, indent=4)

print("\nDetection results saved to ObjectDetection/detections.json")
