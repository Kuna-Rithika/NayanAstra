import cv2
import json
import numpy as np

from pathlib import Path
from ultralytics import YOLO

VIDEO_PATH = "datasets/street_videos/street1.mp4"

OUTPUT_DIR = Path("outputs/segmentation")
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

OUTPUT_PATH = OUTPUT_DIR / "video_free_space.json"

model = YOLO("yolo26n-sem.pt")

cap = cv2.VideoCapture(VIDEO_PATH)

if not cap.isOpened():
    raise FileNotFoundError(VIDEO_PATH)

fps = cap.get(cv2.CAP_PROP_FPS)

if fps <= 0:
    cap.release()
    raise ValueError("Invalid video FPS")

FRAME_INTERVAL = 5

ROAD_ID = 0
SIDEWALK_ID = 1

frame_id = 0
output = []


def percentage(mask):

    if mask.size == 0:
        return 0.0

    return round(
        float(np.mean(mask) * 100), 2
    )


try:

    while True:

        success, frame = cap.read()

        if not success:
            break

        frame_id += 1

        # Match depth movement frame IDs
        if (frame_id - 1) % FRAME_INTERVAL != 0:
            continue

        result = model.predict(
            frame,
            imgsz=640,
            device="cpu",
            verbose=False
        )[0]

        if result.semantic_mask is None:
            output.append({
                "frame_id": frame_id,
                "timestamp": round(
                    (frame_id - 1) / fps, 3
                ),
                "segmentation_available": False
            })
            continue

        mask = (
            result.semantic_mask.data
            .cpu()
            .numpy()
            .squeeze()
        )

        if mask.ndim != 2:
            raise ValueError("Invalid semantic mask")

        height, width = frame.shape[:2]

        mask = cv2.resize(
            mask.astype(np.float32),
            (width, height),
            interpolation=cv2.INTER_NEAREST
        ).astype(np.int32)

        road_mask = mask == ROAD_ID
        sidewalk_mask = mask == SIDEWALK_ID

        # Analyse lower half of image
        lower_mask = sidewalk_mask[height // 2:, :]

        left = lower_mask[:, :width // 3]

        center = lower_mask[
            :, width // 3:2 * width // 3
        ]

        right = lower_mask[
            :, 2 * width // 3:
        ]

        free_space = {
            "left": percentage(left),
            "center": percentage(center),
            "right": percentage(right)
        }

        output.append({
            "frame_id": frame_id,
            "timestamp": round(
                (frame_id - 1) / fps, 3
            ),
            "segmentation_available": True,
            "road_percentage": percentage(road_mask),
            "sidewalk_percentage": percentage(
                sidewalk_mask
            ),
            "candidate_free_space_percentage": free_space
        })

        # Create visualization
        overlay = frame.copy()

        overlay[road_mask] = (255, 0, 0)
        overlay[sidewalk_mask] = (0, 255, 0)

        visualization = cv2.addWeighted(
            frame, 0.6,
            overlay, 0.4,
            0
        )

        cv2.line(
            visualization,
            (width // 3, height // 2),
            (width // 3, height),
            (255, 255, 255), 2
        )

        cv2.line(
            visualization,
            (2 * width // 3, height // 2),
            (2 * width // 3, height),
            (255, 255, 255), 2
        )

        cv2.imwrite(
            str(
                OUTPUT_DIR /
                f"frame_{frame_id:04d}.jpg"
            ),
            visualization
        )

        print(
            f"Frame {frame_id}: {free_space}"
        )

finally:
    cap.release()

with open(OUTPUT_PATH, "w") as f:
    json.dump(output, f, indent=4)

print("\nVideo free-space analysis completed!")
print("Processed frames:", len(output))
print("Saved to:", OUTPUT_PATH)