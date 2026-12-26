import cv2
import json
from pathlib import Path
from ultralytics import YOLO

VIDEO_PATH = "datasets/street_videos/street1.mp4"

OUTPUT_DIR = Path("outputs/tracking")
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

model = YOLO("yolo26n.pt")

cap = cv2.VideoCapture(VIDEO_PATH)

if not cap.isOpened():
    raise FileNotFoundError(VIDEO_PATH)

fps = cap.get(cv2.CAP_PROP_FPS)
width = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
height = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))

writer = cv2.VideoWriter(
    str(OUTPUT_DIR / "tracked_video.mp4"),
    cv2.VideoWriter_fourcc(*"mp4v"),
    fps,
    (width, height)
)

if not writer.isOpened():
    cap.release()
    raise RuntimeError("Cannot create output video")

frame_id = 0
tracking_data = []

try:
    while cap.isOpened():

        success, frame = cap.read()

        if not success:
            break

        frame_id += 1

        results = model.track(
            frame,
            persist=True,
            tracker="bytetrack.yaml",
            conf=0.25,
            imgsz=640,
            device="cpu",
            verbose=False
        )

        result = results[0]
        objects = []

        if result.boxes is not None:

            for box in result.boxes:

                if box.id is None:
                    continue

                track_id = int(box.id.item())
                class_id = int(box.cls.item())
                confidence = float(box.conf.item())

                x1, y1, x2, y2 = map(
                    int, box.xyxy[0].tolist()
                )

                center_x = (x1 + x2) // 2
                center_y = (y1 + y2) // 2

                objects.append({
                    "track_id": track_id,
                    "class": model.names[class_id],
                    "bbox": [x1, y1, x2, y2],
                    "confidence": round(confidence, 3),
                    "center": [center_x, center_y]
                })

        tracking_data.append({
            "frame_id": frame_id,
            "timestamp": round((frame_id - 1) / fps, 3),
            "objects": objects
        })

        writer.write(result.plot())

        print(
            f"Frame {frame_id}: "
            f"{len(objects)} tracked objects"
        )

finally:
    cap.release()
    writer.release()

with open(OUTPUT_DIR / "tracking.json", "w") as file:
    json.dump(tracking_data, file, indent=4)

print("\nTracking completed!")
print("Total frames:", frame_id)
print("Video and JSON saved successfully!")