# Team Trained Model Weights

Drop the **uncommitted** trained weight files from Members 1 and 3 here (large binary weights are ignored by `.gitignore`):

| File | Owner / Branch | Env Var in `backend/.env` |
|---|---|---|
| `pothole_best.pt` | **Member 1** (`origin/main`: `runs/detect/ObjectDetection/runs/pothole_yolo26n/weights/best.pt`) | `POTHOLE_MODEL_PATH=models/pothole_best.pt` |
| `ppo_navigation_v2.zip` | **Member 3** (`origin/main`: `ReinforcementLearning/ppo_navigation_v2.zip`) | `RL_MODEL_PATH=models/ppo_navigation_v2.zip` |

Pretrained models download automatically on first run when `AI_ENGINE=real`:
- **Member 1:** `yolo26n.pt` (via `ultralytics`)
- **Member 2:** `depth-anything/Depth-Anything-V2-Small-hf` (via `transformers`)

If `ppo_navigation_v2.zip` is not yet placed here, `RealNavigationEngine` falls back transparently to a conservative sector-based safety policy (`model_version` shows `rules-fallback(no-rl-zip)`).
