import cv2
import numpy as np
import json
from pathlib import Path

IMAGE_PATH = "datasets/street_images/street2.jpg"
OUTPUT_DIR = Path("outputs/segmentation")

image = cv2.imread(IMAGE_PATH)

mask = np.load(
    OUTPUT_DIR / "semantic_mask.npy"
)

height, width = mask.shape

# Class IDs from Member 1 model
ROAD = 0
SIDEWALK = 1

# Extract road and sidewalk separately
road_mask = (mask == ROAD)
sidewalk_mask = (mask == SIDEWALK)

# Candidate pedestrian space
free_space = sidewalk_mask.astype(np.uint8) * 255

# Save binary mask
cv2.imwrite(
    str(OUTPUT_DIR / "free_space_mask.png"),
    free_space
)

# Create visualization
overlay = image.copy()

overlay[sidewalk_mask] = (0, 255, 0)
overlay[road_mask] = (255, 0, 0)

visualization = cv2.addWeighted(
    image, 0.6, overlay, 0.4, 0
)

# Divide lower image into three regions
lower_region = sidewalk_mask[height // 2:, :]

left = lower_region[:, :width // 3]

center = lower_region[
    :, width // 3:2 * width // 3
]

right = lower_region[:, 2 * width // 3:]


def free_space_percentage(region):
    return round(float(np.mean(region) * 100), 2)


directions = {
    "left": free_space_percentage(left),
    "center": free_space_percentage(center),
    "right": free_space_percentage(right)
}

# Draw region boundaries
for x in [width // 3, 2 * width // 3]:
    cv2.line(
        visualization,
        (x, height // 2),
        (x, height - 1),
        (255, 255, 255),
        2
    )

# Prepare JSON output
output = {
    "frame_id": 1,
    "image": IMAGE_PATH,
    "road_percentage": free_space_percentage(road_mask),
    "sidewalk_percentage": free_space_percentage(sidewalk_mask),
    "candidate_free_space_percentage": directions
}

with open(OUTPUT_DIR / "free_space.json", "w") as file:
    json.dump(output, file, indent=4)

cv2.imwrite(
    str(OUTPUT_DIR / "free_space_visualization.png"),
    visualization
)

print(json.dumps(output, indent=4))
print("Free-space analysis completed!")