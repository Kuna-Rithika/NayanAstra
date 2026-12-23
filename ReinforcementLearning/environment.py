import gymnasium as gym
from gymnasium import spaces
import numpy as np

def is_path_available(start, goal, obstacles, grid_size):

    from collections import deque

    queue = deque([start])
    visited = {start}

    directions = [
        (0, 1),
        (0, -1),
        (1, 0),
        (-1, 0)
    ]

    while queue:

        x, y = queue.popleft()

        if (x, y) == goal:
            return True

        for dx, dy in directions:

            nx = x + dx
            ny = y + dy

            next_position = (nx, ny)

            if (
                0 <= nx < grid_size
                and 0 <= ny < grid_size
                and next_position not in obstacles
                and next_position not in visited
            ):

                visited.add(next_position)
                queue.append(next_position)

    return False

class NavigationEnv(gym.Env):

    def __init__(self):
        super().__init__()

        self.grid_size = 10
        self.max_distance = 10

        # Actions: Forward, Left, Right, Stop
        self.action_space = spaces.Discrete(4)

        # Observations:
        # Front, Front-left, Front-right, Left, Right
        # Goal direction, Goal distance
        
        self.observation_space = spaces.Box(
            low=np.array([0, 0, 0, 0, 0, -1, -1, 0], dtype=np.float32),
            high=np.array([10, 10, 10, 10, 10, 1, 1, 10], dtype=np.float32),
            dtype=np.float32
        )
        
        self.agent = None
        self.goal = None
        self.direction = 0
        self.obstacles = set()
        self.steps = 0

        # Direction: 0=North, 1=West, 2=South, 3=East
        self.movement_directions = [
            (0, 1),
            (-1, 0),
            (0, -1),
            (1, 0)
        ]

    def get_observation(self):

        x, y = self.agent

        distances = [10, 10, 10, 10, 10]

        dx, dy = self.movement_directions[self.direction]

        for ox, oy in self.obstacles:

            rx = ox - x
            ry = oy - y

            forward = rx * dx + ry * dy
            side = rx * dy - ry * dx

            # Front
            if forward > 0 and side == 0:
                distances[0] = min(distances[0], forward)

            # Front-left
            elif forward > 0 and side < 0 and abs(side) == forward:
                distance = np.sqrt(forward**2 + side**2)
                distances[1] = min(distances[1], distance)

            # Front-right
            elif forward > 0 and side > 0 and side == forward:
                distance = np.sqrt(forward**2 + side**2)
                distances[2] = min(distances[2], distance)

            # Left
            elif forward == 0 and side < 0:
                distances[3] = min(distances[3], abs(side))

            # Right
            elif forward == 0 and side > 0:
                distances[4] = min(distances[4], side)

        gx, gy = self.goal

        goal_angle = np.arctan2(gy - y, gx - x)

        heading_angles = [
            np.pi / 2,
            np.pi,
            3 * np.pi / 2,
            0
        ]

        relative_goal_angle = (
            goal_angle - heading_angles[self.direction]
        )

        goal_sin = np.sin(relative_goal_angle)
        goal_cos = np.cos(relative_goal_angle)

        goal_distance = np.sqrt(
            (gx - x) ** 2 + (gy - y) ** 2
        )

        observation = distances + [
            goal_sin,
            goal_cos,
            min(goal_distance, 10)
        ]

        return np.array(observation, dtype=np.float32)
    
    def reset(self, seed=None, options=None):

        super().reset(seed=seed)

        self.agent = [0, 0]
        self.goal = [9, 9]

        self.direction = 0
        self.steps = 0

        while True:

            self.obstacles = set()

            # Generate 12 random obstacles
            while len(self.obstacles) < 12:

                x = self.np_random.integers(0, self.grid_size)
                y = self.np_random.integers(0, self.grid_size)

                if (x, y) not in {
                    (0, 0),
                    (9, 9)
                }:
                    self.obstacles.add((x, y))

            if is_path_available(
                tuple(self.agent),
                tuple(self.goal),
                self.obstacles,
                self.grid_size
            ):
                break

        return self.get_observation(), {}

    def step(self, action):

        self.steps += 1

        old_distance = np.linalg.norm(
            np.array(self.goal) - np.array(self.agent)
        )

        reward = -0.5
        terminated = False
        truncated = False
        collision = False

        # Turn left
        if action == 1:
            self.direction = (
                self.direction + 1
            ) % 4

        # Turn right
        elif action == 2:
            self.direction = (
                self.direction - 1
            ) % 4

        # Stop
        elif action == 3:
            reward = -2

        # Move forward
        elif action == 0:

            x, y = self.agent

            dx, dy = self.movement_directions[
                self.direction
            ]

            new_position = (x + dx, y + dy)

            if (
                new_position[0] < 0
                or new_position[0] >= self.grid_size
                or new_position[1] < 0
                or new_position[1] >= self.grid_size
                or new_position in self.obstacles
            ):
                reward = -20
                collision = True

            else:
                self.agent = list(new_position)

        # Reward progress toward goal
        new_distance = np.linalg.norm(
            np.array(self.goal) - np.array(self.agent)
        )

        if not collision:
            reward += 2 * (old_distance - new_distance)

        # Goal reached
        if tuple(self.agent) == tuple(self.goal):
            reward += 100
            terminated = True

        # Maximum episode length
        if self.steps >= 100 and not terminated:
            truncated = True

        return (
            self.get_observation(),
            reward,
            terminated,
            truncated,
            {"collision": collision}
        )
        
    