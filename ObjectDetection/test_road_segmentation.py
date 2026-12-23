from ultralytics import YOLO
from pathlib import Path

# Load pretrained YOLO26 semantic segmentation model
model = YOLO("yolo26n-sem.pt")

# BDD100K test images
image_folder = Path("ObjectDetection/dataset/bdd100k/test")

# Select 10 images
images = sorted(image_folder.glob("*.jpg"))[:10]

if not images:
    print("No BDD100K images found.")

else:
    print(f"Testing semantic segmentation on {len(images)} images...\n")

    results = model.predict(
        source=[str(img) for img in images],
        imgsz=640,
        device="cpu",
        save=True,
        project="ObjectDetection/runs",
        name="bdd100k_road_segmentation",
        exist_ok=True
    )

    for image, result in zip(images, results):
        print(f"Image: {image.name}")

        if result.semantic_mask is not None:
            print("Semantic segmentation mask generated.")
        else:
            print("No semantic mask generated.")

    print("\nRoad segmentation testing completed!")
    print("Check the saved output images.")
