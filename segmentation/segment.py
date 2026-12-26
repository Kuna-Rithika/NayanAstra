from ultralytics import YOLO
from pathlib import Path
import numpy as np
import cv2


IMAGE_PATH = "datasets/street_images/street2.jpg"

OUTPUT_DIR = Path("outputs/segmentation")
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

# Load Member 1 segmentation model
model = YOLO("yolo26n-sem.pt")

# Check supported classes
print("\nSupported classes:")
print(model.names)

# Run semantic segmentation
results = model.predict(
    source=IMAGE_PATH,
    imgsz=640,
    device="cpu",
    save=True,
    project=str(OUTPUT_DIR),
    name="prediction",
    exist_ok=True
)

for result in results:

    if result.semantic_mask is not None:

        mask = result.semantic_mask.data

        if hasattr(mask, "cpu"):
            mask = mask.cpu().numpy()

        mask = np.asarray(mask).squeeze()

        if mask.ndim != 2:
            raise ValueError(f"Unexpected mask shape: {mask.shape}")

        image = cv2.imread(IMAGE_PATH)
        height, width = image.shape[:2]

        mask = cv2.resize(
            mask.astype(np.uint8),
            (width, height),
            interpolation=cv2.INTER_NEAREST
        )

        np.save(
            OUTPUT_DIR / "semantic_mask.npy",
            mask
        )

        print("Semantic mask saved successfully!")
        print("Mask shape:", mask.shape)
        print("Detected class IDs:", np.unique(mask))

    else:
        print("No semantic segmentation mask generated.")