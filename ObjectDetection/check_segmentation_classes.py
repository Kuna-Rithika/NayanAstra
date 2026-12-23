from ultralytics import YOLO

# Load the semantic segmentation model
model = YOLO("yolo26n-sem.pt")

print("Model task:", model.task)
print("\nSemantic segmentation classes:")

for class_id, class_name in model.names.items():
    print(f"{class_id}: {class_name}")

print("\nChecking road and sidewalk classes...")

road_found = any(name.lower() == "road" for name in model.names.values())
sidewalk_found = any(name.lower() == "sidewalk" for name in model.names.values())

print("Road class available:", road_found)
print("Sidewalk class available:", sidewalk_found)
