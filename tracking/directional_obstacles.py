
import json
import cv2

INPUT_PATH = "outputs/tracking/collision_risk.json"
OUTPUT_PATH = "outputs/tracking/directional_obstacles.json"
VIDEO_PATH = "datasets/street_videos/street1.mp4"

# Get actual frame width
cap = cv2.VideoCapture(VIDEO_PATH)
width = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
cap.release()

if width <= 0:
    raise ValueError("Unable to read video dimensions")

# Define five directional zones
zone_names = [
    "left",
    "front_left",
    "front",
    "front_right",
    "right"
]

zone_width = width / 5

zones = {
    name: (i * zone_width, (i + 1) * zone_width)
    for i, name in enumerate(zone_names)
}

# Load collision risk data
with open(INPUT_PATH, "r") as f:
    frames = json.load(f)

output = []

for frame in frames:

    directional_obstacles = {
        name: None for name in zone_names
    }

    for obj in frame["objects"]:

        depth = obj.get("normalized_relative_depth")

        if depth is None:
            continue

        x1, y1, x2, y2 = obj["bbox"]

        for name, (start, end) in zones.items():

            # Check whether object overlaps this zone
            overlap = min(x2, end) - max(x1, start)

            if overlap <= 0:
                continue

            current = directional_obstacles[name]

            # Higher relative depth means closer
            if current is None or depth > current["relative_proximity"]:

                directional_obstacles[name] = {
                    "track_id": obj["track_id"],
                    "class": obj["class"],
                    "relative_proximity": depth,
                    "collision_risk": obj["collision_risk"],
                    "movement": obj["depth_based_movement"],
                    "in_navigation_path": obj["in_navigation_path"]
                }

    output.append({
        "frame_id": frame["frame_id"],
        "timestamp": frame["timestamp"],
        "overall_risk": frame["overall_risk"],
        "directional_obstacles": directional_obstacles
    })

with open(OUTPUT_PATH, "w") as f:
    json.dump(output, f, indent=4)

print("Directional obstacle estimation completed!")
print("Processed frames:", len(output))
print("Output saved:", OUTPUT_PATH)
