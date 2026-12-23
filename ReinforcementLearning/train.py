from ReinforcementLearning.environment import NavigationEnv
from stable_baselines3 import PPO
from stable_baselines3.common.env_checker import check_env
from environment import NavigationEnv

# Create environment
env = NavigationEnv()

# Validate environment
check_env(env)

print("Environment validation passed!")

# Create PPO model
model = PPO(
    "MlpPolicy",
    env,
    learning_rate=0.0003,
    n_steps=512,
    batch_size=64,
    n_epochs=10,
    gamma=0.99,
    gae_lambda=0.95,
    clip_range=0.2,
    ent_coef=0.01,
    verbose=1,
    device="cpu"
)

print("\nStarting PPO training...")

# Train model
model.learn(total_timesteps=100000)

# Save model
model.save("ppo_navigation_v2")

print("\nTraining completed!")
print("Model saved as ppo_navigation_v2.zip")