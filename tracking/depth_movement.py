import cv2
import json
import torch
import numpy as np
import torch.nn.functional as F

from PIL import Image
from pathlib import Path
from transformers import (
    AutoImageProcessor,
    AutoModelForDepthEstimation
)

VIDEO_PATH = "datasets/street_videos/street1.mp4"
INPUT_PATH = "outputs/tracking/movement.json"
OUTPUT_PATH = "outputs/tracking/depth_movement.json"

MODEL_ID = "depth-anything/Depth-Anything-V2-Small-hf"

device = "mps" if torch.backends.mps.is_available() else "cpu"

processor = AutoImageProcessor.from_pretrained(MODEL_ID)

model = AutoModelForDepthEstimation.from_pretrained(
    MODEL_ID
).to(device)

model.eval()

print("Using device:", device)

with open(INPUT_PATH) as f:
    tracking_data = json.load(f)

frames = {
    frame["frame_id"]: frame
    for frame in tracking_data
}

cap = cv2.VideoCapture(VIDEO_PATH)

if not cap.isOpened():
    raise FileNotFoundError(VIDEO_PATH)

history = {}
output = []

frame_id = 0

# Process every fifth frame to reduce computation
FRAME_INTERVAL = 5
DEPTH_THRESHOLD = 0.05
AREA_THRESHOLD = 0.15


def estimate_depth(frame):

    rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
    image = Image.fromarray(rgb)

    inputs = processor(
        images=image,
        return_tensors="pt"
    ).to(device)

    with torch.no_grad():
        prediction = model(**inputs).predicted_depth

    depth = F.interpolate(
        prediction.unsqueeze(1),
        size=frame.shape[:2],
        mode="bicubic",
        align_corners=False
    ).squeeze().cpu().numpy()

    low, high = np.percentile(depth, [2, 98])

    normalized = (depth - low) / max(high - low, 1e-6)

    return np.clip(normalized, 0, 1)


try:

    while True:

        success, frame = cap.read()

        if not success:
            break

        frame_id += 1

        if (frame_id - 1) % FRAME_INTERVAL != 0:
            continue

        if frame_id not in frames:
            continue

        depth_map = estimate_depth(frame)

        height, width = depth_map.shape

        frame_data = frames[frame_id]
        timestamp = frame_data["timestamp"]

        objects = []

        for obj in frame_data["objects"]:

            track_id = obj["track_id"]

            x1, y1, x2, y2 = obj["bbox"]

            x1 = max(0, min(x1, width))
            x2 = max(0, min(x2, width))
            y1 = max(0, min(y1, height))
            y2 = max(0, min(y2, height))

            region = depth_map[y1:y2, x1:x2]

            if region.size == 0:
                continue

            region = region[np.isfinite(region)]

            if region.size == 0:
                continue

            relative_depth = float(np.median(region))

            area = (x2 - x1) * (y2 - y1)

            depth_change = None
            area_change = None
            movement = "unknown"

            if track_id in history:

                previous = history[track_id]

                elapsed = timestamp - previous["timestamp"]

                if 0 < elapsed <= 1.0:

                    depth_change = (
                        relative_depth - previous["depth"]
                    )

                    area_change = (
                        (area - previous["area"])
                        / max(previous["area"], 1)
                    )

                    if (
                        depth_change > DEPTH_THRESHOLD
                        and area_change > AREA_THRESHOLD
                    ):
                        movement = "possibly_approaching"

                    elif (
                        depth_change < -DEPTH_THRESHOLD
                        and area_change < -AREA_THRESHOLD
                    ):
                        movement = "possibly_moving_away"

                    elif (
                        abs(depth_change) <= DEPTH_THRESHOLD
                        and obj["movement"] in [
                            "moving_left",
                            "moving_right"
                        ]
                    ):
                        movement = "possible_crossing"

                    elif (
                        abs(depth_change) <= DEPTH_THRESHOLD
                        and abs(area_change) <= AREA_THRESHOLD
                        and obj["movement"] == "low_image_motion"
                    ):
                        movement = "low_image_motion"

                    else:
                        movement = "uncertain"

            history[track_id] = {
                "depth": relative_depth,
                "area": area,
                "timestamp": timestamp
            }

            objects.append({
                **obj,
                "normalized_relative_depth": round(
                    relative_depth, 3
                ),
                "depth_change": (
                    round(depth_change, 3)
                    if depth_change is not None else None
                ),
                "depth_based_movement": movement
            })

        output.append({
            "frame_id": frame_id,
            "timestamp": timestamp,
            "objects": objects
        })

        print(
            f"Frame {frame_id}: "
            f"{len(objects)} objects analysed"
        )

finally:
    cap.release()

with open(OUTPUT_PATH, "w") as f:
    json.dump(output, f, indent=4)

print("\nDepth movement analysis completed!")
print("Processed frames:", len(output))
print("Saved to:", OUTPUT_PATH)