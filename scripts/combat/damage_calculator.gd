class_name DamageCalculator
extends RefCounted
## Hệ thống tính sát thương thực tế: Sát thương cơ bản, Hệ số kỹ năng, Giảm trừ Phòng thủ, Tỷ lệ & Sát thương Chí mạng.

static func compute_damage(
	attacker_atk: float,
	defender_def: float,
	skill_multiplier: float = 1.0,
	crit_chance: float = 0.15,
	crit_multiplier: float = 1.75,
	deterministic_seed: int = -1
) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if deterministic_seed >= 0:
		rng.seed = deterministic_seed
	else:
		rng.randomize()

	var defense_factor := 100.0 / (100.0 + maxf(0.0, defender_def))
	var variance := rng.randf_range(0.95, 1.05)
	var raw := maxf(1.0, attacker_atk * skill_multiplier * defense_factor * variance)

	var is_crit := rng.randf() < clampf(crit_chance, 0.0, 0.95)
	if is_crit:
		raw *= maxf(1.2, crit_multiplier)

	return {
		"damage": maxf(1.0, roundf(raw)),
		"is_crit": is_crit,
	}
