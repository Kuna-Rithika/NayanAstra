
import cv2
import numpy as np

# Load depth map
depth = np.load("outputs/depth_maps/depth_raw.npy")

# Load original street image
image = cv2.imread("datasets/street_images/street1.jpg")


# Function to calculate object depth
def get_object_depth(x1, y1, x2, y2):

    object_region = depth[y1:y2, x1:x2]

    if object_region.size == 0:
        return None

    median_depth = np.median(object_region)

    return float(median_depth)


# Manually defined bounding boxes
objects = {
    "Pedestrian": (100, 200, 300, 600),
    "Vehicle": (500, 200, 900, 700),
    "Building": (1000, 100, 1500, 500)
}


# Draw bounding boxes and depth values
for name, box in objects.items():

    x1, y1, x2, y2 = box

    value = get_object_depth(x1, y1, x2, y2)

    print(name, "Depth:", value)

    cv2.rectangle(
        image,
        (x1, y1),
        (x2, y2),
        (0, 255, 0),
        3
    )

    label = f"{name}: {value:.2f}"

    cv2.putText(
        image,
        label,
        (x1, max(y1 - 10, 30)),
        cv2.FONT_HERSHEY_SIMPLEX,
        1,
        (0, 255, 0),
        2
    )


# Save visualization
cv2.imwrite(
    "outputs/depth_maps/object_depth_visualization.png",
    image
)

print("Visualization saved successfully!")
