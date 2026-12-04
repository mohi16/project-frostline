class_name Balance
extends Resource
## Global balance values. Read-only at runtime (spec 5.3, 16.2 rule 11).

## Fixed simulation tick rate in Hz.
@export var sim_tick_rate_hz: int = 10
## Player top speed on the ground, metres per second.
@export var player_move_speed: float = 5.0
## How quickly the player reaches top speed, metres per second squared.
@export var player_acceleration: float = 40.0
## How quickly the player stops when input is released, metres per second squared.
@export var player_deceleration: float = 50.0
