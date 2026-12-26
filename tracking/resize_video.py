import cv2
from pathlib import Path

input_path = Path.home() / "Downloads" / "street1.mp4"

output_path = Path("datasets/street_videos/street1.mp4")
output_path.parent.mkdir(parents=True, exist_ok=True)

cap = cv2.VideoCapture(str(input_path))

if not cap.isOpened():
    raise FileNotFoundError(input_path)

original_fps = cap.get(cv2.CAP_PROP_FPS)
target_fps = 15
width = 720
height = 1280

if original_fps <= 0:
    raise ValueError("Invalid video FPS")

writer = cv2.VideoWriter(
    str(output_path),
    cv2.VideoWriter_fourcc(*"mp4v"),
    target_fps,
    (width, height)
)

if not writer.isOpened():
    cap.release()
    raise RuntimeError("Cannot create output video")

frame_count = 0
saved_frames = 0

while True:
    success, frame = cap.read()

    if not success:
        break

    if frame_count / original_fps >= saved_frames / target_fps:
        frame = cv2.resize(frame, (width, height))
        writer.write(frame)
        saved_frames += 1

    frame_count += 1

cap.release()
writer.release()

print("Video converted successfully!")
print("Original FPS:", original_fps)
print("Output FPS:", target_fps)
print("Saved frames:", saved_frames)
print("Saved to:", output_path)