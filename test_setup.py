import torch
import cv2
import numpy as np

print("PyTorch:", torch.__version__)
print("OpenCV:", cv2.__version__)
print("NumPy:", np.__version__)

print("MPS available:", torch.backends.mps.is_available())

print("Setup successful!")

device = torch.device("mps" if torch.backends.mps.is_available() else "cpu")

x = torch.rand(1000, 1000, device=device)
y = torch.matmul(x, x)

print("Device:", device)
print("Tensor computation successful:", y.shape)