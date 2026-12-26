
import torch
import numpy as np
import cv2

from PIL import Image
from transformers import AutoImageProcessor, AutoModelForDepthEstimation
import torch.nn.functional as F


# 1. Select the device
if torch.backends.mps.is_available():
    DEVICE = "mps"
else:
    DEVICE = "cpu"

MODEL_NAME = "depth-anything/Depth-Anything-V2-Small-hf"


# 2. Load the pretrained model
print("Loading Depth Anything V2...")

processor = AutoImageProcessor.from_pretrained(MODEL_NAME)

model = AutoModelForDepthEstimation.from_pretrained(
    MODEL_NAME
)

model = model.to(DEVICE)
model.eval()

print("Model loaded successfully!")
print("Using device:", DEVICE)


# 3. Generate depth map
def estimate_depth(image_path, output_path):

    # Read original image
    image = Image.open(image_path).convert("RGB")

    # Prepare image for model
    inputs = processor(
        images=image,
        return_tensors="pt"
    )

    # Move input to selected device
    inputs = {
        key: value.to(DEVICE)
        for key, value in inputs.items()
    }

    # Predict depth
    with torch.no_grad():
        outputs = model(**inputs)

    # Resize prediction to original image dimensions
    prediction = F.interpolate(
        outputs.predicted_depth.unsqueeze(1),
        size=(image.height, image.width),
        mode="bicubic",
        align_corners=False
    )

    # Convert tensor to NumPy
    depth = prediction.squeeze().cpu().numpy()

    # Normalize for visualization
    depth_min = depth.min()
    depth_max = depth.max()

    depth_normalized = (
        (depth - depth_min) /
        (depth_max - depth_min + 1e-8)
        * 255
    ).astype(np.uint8)

    # Apply colour map
    depth_colored = cv2.applyColorMap(
        depth_normalized,
        cv2.COLORMAP_INFERNO
    )

    # Save raw relative depth values
    np.save("outputs/depth_maps/depth_raw.npy", depth)

    # Save grayscale depth map
    cv2.imwrite(
        "outputs/depth_maps/depth_gray.png",
        depth_normalized
    )

    # Save coloured depth map
    cv2.imwrite(
        output_path,
        depth_colored
    )

    print("Depth estimation completed!")
    print("Depth map saved:", output_path)
    print("Depth map shape:", depth.shape)


# 4. Run the model
if __name__ == "__main__":

    image_path = "datasets/street_images/street1.jpg"

    output_path = "outputs/depth_maps/depth_colored.png"

    estimate_depth(image_path, output_path)
