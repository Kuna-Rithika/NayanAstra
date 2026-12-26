
import json

OBSTACLE_PATH = "outputs/tracking/directional_obstacles.json"
FREE_SPACE_PATH = "outputs/segmentation/video_free_space.json"
OUTPUT_PATH = "outputs/navigation/navigation_input.json"

with open(OBSTACLE_PATH, "r") as f:
    obstacle_frames = json.load(f)

with open(FREE_SPACE_PATH, "r") as f:
    free_space_frames = json.load(f)

# Index segmentation results by frame ID
free_space_map = {
    frame["frame_id"]: frame
    for frame in free_space_frames
}

directions = [
    "left",
    "front_left",
    "front",
    "front_right",
    "right"
]

output = []

for frame in obstacle_frames:

    frame_id = frame["frame_id"]

    # Combine only matching frames
    if frame_id not in free_space_map:
        continue

    segmentation = free_space_map[frame_id]

    if not segmentation["segmentation_available"]:
        continue

    # Verify timestamp alignment
    if abs(frame["timestamp"] - segmentation["timestamp"]) > 0.01:
        print(f"Timestamp mismatch: frame {frame_id}")
        continue

    obstacles = frame["directional_obstacles"]

    proximity = {}

    for direction in directions:

        obstacle = obstacles.get(direction)

        proximity[direction] = (
            obstacle["relative_proximity"]
            if obstacle is not None
            else None
        )

    free_space = segmentation[
        "candidate_free_space_percentage"
    ]

    # Convert percentages to values between 0 and 1
    normalized_free_space = {
        direction: round(value / 100, 4)
        for direction, value in free_space.items()
    }

    output.append({
        "frame_id": frame_id,
        "timestamp": frame["timestamp"],
        "obstacle_proximity": proximity,
        "free_space": normalized_free_space,
        "road_percentage": segmentation["road_percentage"],
        "sidewalk_percentage": segmentation["sidewalk_percentage"],
        "overall_risk": frame["overall_risk"],
        "directional_obstacles": obstacles
    })

with open(OUTPUT_PATH, "w") as f:
    json.dump(output, f, indent=4)

print("Navigation data fusion completed!")
print("Obstacle frames:", len(obstacle_frames))
print("Segmentation frames:", len(free_space_frames))
print("Combined frames:", len(output))
print("Output saved:", OUTPUT_PATH)
