from ultralytics import YOLO
from pathlib import Path

# Load our custom-trained pothole model
model = YOLO(
    r"runs\detect\ObjectDetection\runs\pothole_yolo26n\weights\best.pt"
)

# Validation dataset folders
image_folder = Path("ObjectDetection/dataset/BharatPotHole/valid/images")
label_folder = Path("ObjectDetection/dataset/BharatPotHole/valid/labels")

# Find images that have pothole annotations
image_extensions = [".jpg", ".jpeg", ".png", ".webp"]
images = []

for label_file in sorted(label_folder.glob("*.txt")):
    if label_file.read_text().strip():
        for ext in image_extensions:
            image_path = image_folder / (label_file.stem + ext)

            if image_path.exists():
                images.append(image_path)
                break

# Select 10 annotated images
images = images[:10]

if not images:
    print("No annotated pothole images found.")
    print("Check the validation image and label folders.")

else:
    print(f"Testing on {len(images)} images containing pothole annotations...\n")

    results = model.predict(
        source=[str(img) for img in images],
        imgsz=640,
        conf=0.25,
        device="cpu",
        save=True,
        project="ObjectDetection/runs",
        name="pothole_test_final",
        exist_ok=True
    )

    total_detections = 0

    for image, result in zip(images, results):
        count = len(result.boxes)
        total_detections += count

        print(f"{image.name}: {count} pothole(s) detected")

        for box in result.boxes:
            confidence = float(box.conf[0])
            print(f"    Confidence: {confidence:.3f}")

    print("\nTesting completed!")
    print(f"Images tested: {len(images)}")
    print(f"Total detections: {total_detections}")
    print("Prediction images saved in pothole_test_final.")
