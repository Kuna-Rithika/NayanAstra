import json
from pathlib import Path
from collections import Counter

INPUT_PATH = Path(
    "outputs/tracking/depth_movement.json"
)

OUTPUT_PATH = Path(
    "outputs/tracking/collision_risk.json"
)

FRAME_WIDTH = 720
FRAME_HEIGHT = 1280

# Experimental thresholds
CLOSE_DEPTH = 0.75
MEDIUM_DEPTH = 0.50

# Central navigation corridor
PATH_LEFT = FRAME_WIDTH * 0.35
PATH_RIGHT = FRAME_WIDTH * 0.65

with open(INPUT_PATH) as f:
    data = json.load(f)


def calculate_risk(obj):

    depth = obj.get("normalized_relative_depth")
    movement = obj.get("depth_based_movement")

    x1, y1, x2, y2 = obj["bbox"]
    cx, cy = obj["center"]

    if cx < FRAME_WIDTH / 3:
        position = "left"

    elif cx > FRAME_WIDTH * 2 / 3:
        position = "right"

    else:
        position = "center"

    in_path = (
        x2 > PATH_LEFT
        and x1 < PATH_RIGHT
        and y2 > FRAME_HEIGHT * 0.5
    )

    approaching = movement == "possibly_approaching"

    crossing = movement == "possible_crossing"

    if depth is None:

        risk = "UNKNOWN"
        reason = "Depth unavailable"

    elif in_path and depth >= CLOSE_DEPTH:

        risk = "HIGH"
        reason = "Close object in central path"

    elif (
        in_path
        and approaching
        and depth >= MEDIUM_DEPTH
    ):

        risk = "HIGH"
        reason = "Possible approaching obstacle"

    elif crossing and depth >= MEDIUM_DEPTH:

        risk = "MEDIUM"
        reason = "Possible crossing obstacle"

    elif in_path and depth >= MEDIUM_DEPTH:

        risk = "MEDIUM"
        reason = "Obstacle in central path"

    elif approaching or depth >= CLOSE_DEPTH:

        risk = "MEDIUM"
        reason = "Possible nearby or approaching object"

    elif movement in ["unknown", "uncertain"]:

        risk = "UNKNOWN"
        reason = "Insufficient movement evidence"

    else:

        risk = "LOW"
        reason = "No strong risk indicators"

    return {
        **obj,
        "position": position,
        "in_navigation_path": in_path,
        "collision_risk": risk,
        "risk_reason": reason
    }


output = []
risk_counts = Counter()

for frame in data:

    objects = []

    for obj in frame["objects"]:

        result = calculate_risk(obj)

        objects.append(result)

        risk_counts[result["collision_risk"]] += 1

    risks = [
        obj["collision_risk"]
        for obj in objects
    ]

    if "HIGH" in risks:
        overall_risk = "HIGH"

    elif "MEDIUM" in risks:
        overall_risk = "MEDIUM"

    elif "UNKNOWN" in risks or not objects:
        overall_risk = "UNKNOWN"

    else:
        overall_risk = "LOW"

    output.append({
        "frame_id": frame["frame_id"],
        "timestamp": frame["timestamp"],
        "overall_risk": overall_risk,
        "objects": objects
    })

with open(OUTPUT_PATH, "w") as f:
    json.dump(output, f, indent=4)

print("Collision risk analysis completed!")
print("Processed frames:", len(output))

print("\nRisk Summary:")

for risk, count in risk_counts.items():
    print(f"{risk}: {count}")

print("\nOutput saved to:", OUTPUT_PATH)