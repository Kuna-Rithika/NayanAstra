from ultralytics import YOLO
from pathlib import Path

# Load pretrained YOLO26n model
model = YOLO("yolo26n.pt")

# BDD100K test images folder
image_folder = Path("ObjectDetection/dataset/bdd100k/test")

# Select 10 images
images = sorted(image_folder.glob("*.jpg"))[:10]

if not images:
    print("No images found. Check the BDD100K test folder.")

else:
    print(f"Testing YOLO26n on {len(images)} BDD100K images...\n")

    results = model.predict(
        source=[str(img) for img in images],
        imgsz=640,
        conf=0.25,
        device="cpu",
        save=True,
        project="ObjectDetection/runs",
        name="bdd100k_detection_test",
        exist_ok=True
    )

    total_detections = 0

    for image, result in zip(images, results):
        count = len(result.boxes)
        total_detections += count

        print(f"\nImage: {image.name}")
        print(f"Objects detected: {count}")

        for box in result.boxes:
            class_id = int(box.cls[0])
            confidence = float(box.conf[0])
            class_name = model.names[class_id]

            print(f"  {class_name}: {confidence:.2f}")

    print("\nBDD100K testing completed!")
    print(f"Images tested: {len(images)}")
    print(f"Total objects detected: {total_detections}")
    print("Prediction images saved.")
