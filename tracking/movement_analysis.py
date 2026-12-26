import json
from pathlib import Path

INPUT_PATH = Path("outputs/tracking/tracking.json")
OUTPUT_PATH = Path("outputs/tracking/movement.json")

with open(INPUT_PATH) as file:
    tracking_data = json.load(file)

history = {}
movement_data = []

# Initial experimental thresholds
AREA_THRESHOLD = 0.15
HORIZONTAL_THRESHOLD = 0.03
FRAME_WIDTH = 720
MIN_INTERVAL = 0.3
MAX_INTERVAL = 1.0

for frame in tracking_data:

    frame_id = frame["frame_id"]
    timestamp = frame["timestamp"]
    objects = []

    for obj in frame["objects"]:

        track_id = obj["track_id"]
        x1, y1, x2, y2 = obj["bbox"]
        cx, cy = obj["center"]

        area = (x2 - x1) * (y2 - y1)

        movement = "unknown"
        area_change = None
        horizontal_change = None

        if track_id in history:

            previous = history[track_id]
            elapsed = timestamp - previous["timestamp"]

            if MIN_INTERVAL <= elapsed <= MAX_INTERVAL:

                area_change = (
                    (area - previous["area"])
                    / max(previous["area"], 1)
                )

                horizontal_change = (
                    (cx - previous["cx"]) / FRAME_WIDTH
                )

                if area_change > AREA_THRESHOLD:
                    movement = "possibly_approaching"

                elif area_change < -AREA_THRESHOLD:
                    movement = "possibly_moving_away"

                elif horizontal_change > HORIZONTAL_THRESHOLD:
                    movement = "moving_right"

                elif horizontal_change < -HORIZONTAL_THRESHOLD:
                    movement = "moving_left"

                else:
                    movement = "low_image_motion"

        if (
            track_id not in history
            or timestamp - history[track_id]["timestamp"]
            >= MIN_INTERVAL
        ):
            history[track_id] = {
                "area": area,
                "cx": cx,
                "cy": cy,
                "timestamp": timestamp
            }

        objects.append({
            **obj,
            "movement": movement,
            "area_change": (
                round(area_change, 3)
                if area_change is not None else None
            ),
            "horizontal_change": (
                round(horizontal_change, 3)
                if horizontal_change is not None else None
            )
        })

    movement_data.append({
        "frame_id": frame_id,
        "timestamp": timestamp,
        "objects": objects
    })

with open(OUTPUT_PATH, "w") as file:
    json.dump(movement_data, file, indent=4)

print("Movement analysis completed!")
print("Total frames:", len(movement_data))
print("Output saved to:", OUTPUT_PATH)