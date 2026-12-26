import cv2
import numpy as np
import json

from pathlib import Path
from ultralytics import YOLO
from depth_estimator import estimate_depth


# Input and output paths
IMAGE_PATH = "datasets/street_images/street2.jpg"
OUTPUT_DIR = Path("outputs/depth_maps")

OUTPUT_DIR.mkdir(parents=True, exist_ok=True)


# Generate depth map for the same input image
estimate_depth(
    IMAGE_PATH,
    str(OUTPUT_DIR / "depth_colored.png")
)

depth = np.load(OUTPUT_DIR / "depth_raw.npy")
image = cv2.imread(IMAGE_PATH)

if image is None:
    raise FileNotFoundError(IMAGE_PATH)

height, width = image.shape[:2]

if depth.shape != (height, width):
    raise ValueError("Image and depth map dimensions do not match")


# Load Member 1 object detection model
model = YOLO("yolo26n.pt")

results = model.predict(
    source=IMAGE_PATH,
    conf=0.25,
    imgsz=1280,
    device="cpu",
    verbose=True
)


# Calculate relative depth of an object
def get_object_depth(x1, y1, x2, y2):

    object_region = depth[y1:y2, x1:x2]

    valid_values = object_region[
        np.isfinite(object_region)
    ]

    if valid_values.size == 0:
        return None

    return float(np.median(valid_values))


# Store combined results
objects = []

for result in results:

    for box in result.boxes:

        class_id = int(box.cls[0])
        confidence = float(box.conf[0])
        name = model.names[class_id]

        x1, y1, x2, y2 = map(int, box.xyxy[0])

        # Keep bounding boxes inside image
        x1 = max(0, min(x1, width))
        x2 = max(0, min(x2, width))
        y1 = max(0, min(y1, height))
        y2 = max(0, min(y2, height))

        if x2 <= x1 or y2 <= y1:
            continue

        value = get_object_depth(x1, y1, x2, y2)

        objects.append({
            "class": name,
            "bbox": [x1, y1, x2, y2],
            "confidence": round(confidence, 2),
            "relative_depth": (
                round(value, 3)
                if value is not None else None
            )
        })

        if value is None:
            continue

        print(f"{name}: Relative Depth = {value:.3f}")

        # Draw bounding box
        cv2.rectangle(
            image,
            (x1, y1),
            (x2, y2),
            (0, 255, 0),
            3
        )

        label = f"{name}: {value:.2f}"

        cv2.putText(
            image,
            label,
            (x1, max(y1 - 10, 30)),
            cv2.FONT_HERSHEY_SIMPLEX,
            0.8,
            (0, 255, 0),
            2
        )


# Prepare combined JSON
output = {
    "frame_id": 1,
    "image": IMAGE_PATH,
    "depth_type": "relative",
    "objects": objects
}


# Save JSON output
with open(OUTPUT_DIR / "object_depth.json", "w") as file:
    json.dump(output, file, indent=4)


# Save visualization
cv2.imwrite(
    str(OUTPUT_DIR / "object_depth_visualization.png"),
    image
)

print("\nTotal objects:", len(objects))
print("JSON saved successfully!")
print("Visualization saved successfully!")