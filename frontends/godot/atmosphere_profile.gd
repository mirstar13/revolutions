extends Resource
## Authored exterior lighting and haze for one area.

@export var background := Color("#566765")
@export var daylight := Color("#d5e0dc")
@export_range(0.0, 2.0) var daylight_energy := 0.94
@export var ambient := Color("#b2c3bd")
@export_range(0.0, 1.0) var ambient_energy := 0.53
@export var fog_color := Color("#566765")
@export_range(0.0, 0.04, 0.001) var fog_density := 0.0
