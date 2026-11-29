extends Resource
## Presentation timing only; does not change damage, movement or invulnerability.
@export_range(0.08, 0.6, 0.01) var animation_seconds: float = 0.24
@export_range(0.01, 0.4, 0.01) var shake_seconds: float = 0.16
@export_range(1.0, 30.0, 1.0) var shake_frequency_hz: float = 24.0
@export_range(0.0, 0.1, 0.001) var shake_amplitude_m: float = 0.035
