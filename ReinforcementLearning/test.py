from stable_baselines3 import PPO
from environment import NavigationEnv

env = NavigationEnv()

model = PPO.load(
    "ReinforcementLearning/ppo_random_navigation"
)

successes = 0
total_collisions = 0

for episode in range(20):

    obs, info = env.reset()

    terminated = False
    truncated = False

    total_reward = 0
    steps = 0
    collisions = 0

    while not (terminated or truncated):

        action, _ = model.predict(
            obs,
            deterministic=True
        )

        obs, reward, terminated, truncated, info = env.step(
            int(action)
        )

        total_reward += reward
        steps += 1

        if info["collision"]:
            collisions += 1

    success = terminated and env.agent == env.goal

    successes += int(success)
    total_collisions += collisions

    print(
        f"Episode {episode + 1}: "
        f"Success={success}, "
        f"Steps={steps}, "
        f"Reward={total_reward}, "
        f"Collisions={collisions}"
    )

print("\nFinal Results")
print("Success Rate:", successes, "/20")
print("Total Collisions:", total_collisions)

env.close()
