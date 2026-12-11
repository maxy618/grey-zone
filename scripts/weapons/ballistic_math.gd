class_name BallisticMath
extends RefCounted
## Single source of truth for projectile ballistics (SPEC Rev.3 §7.2/§7.3).
## BallisticProjectile (integration) and LeadMarker (solver) both call this
## code path — same gravity factor, same drag model, same constants — so the
## marker predicts exactly where simulated projectiles go (Gate G18).
## All tunables come from WeaponData; only 0/1 literals appear here.

const EPS_LEN2: float = 0.000001
const HALF: float = 0.5
const ZERO: float = 0.0
const ONE: float = 1.0

## SPEC §7.3 iterative intercept solve (reviewer-corrected relative motion):
##   Pp(t) = Ps + Vs*t + dir*Vm*t + 0.5*g*t^2   (projectile inherits Vs)
##   Pt(t) = Pt + Vt*t
##   hit condition => dir*Vm*t = (Pt-Ps) + (Vt-Vs)*t - 0.5*g*t^2 = aim_rel(t)
## Fixed-point iteration with the drag time correction applied to the
## time-of-flight used inside aim_rel (t_eff = t * drag_time_factor), so the
## aim point accounts for drag-slowed flight. Returns
## {dir, aim_point, time_of_flight, iterations} or {} when degenerate
## (zero range). Pure function of (Ps, Vs, Pt, Vt, WeaponData) — headless
## tests call it directly, identically to the in-game marker.
static func solve_intercept(ps: Vector3, vs: Vector3, pt: Vector3, vt: Vector3, data: WeaponData) -> Dictionary:
	var rel_pos: Vector3 = pt - ps
	var rel_vel: Vector3 = vt - vs
	var g: Vector3 = data.gravity_vector()
	var vm: float = data.muzzle_velocity_mps
	var t: float = rel_pos.length() / vm
	var iterations: int = 0
	for i in data.solver_max_iterations:
		iterations = i + 1
		var t_eff: float = t * data.drag_time_factor
		var aim_rel: Vector3 = rel_pos + rel_vel * t_eff - g * (HALF * t_eff * t_eff)
		var t_new: float = aim_rel.length() / vm
		var converged: bool = absf(t_new - t) < data.solver_tolerance_s and iterations >= data.solver_min_iterations
		t = t_new
		if converged:
			break
	var t_final: float = t * data.drag_time_factor
	var aim_final: Vector3 = rel_pos + rel_vel * t_final - g * (HALF * t_final * t_final)
	if aim_final.length_squared() < EPS_LEN2:
		return {}
	return {
		"dir": aim_final.normalized(),
		"aim_point": pt + vt * t_final,
		"time_of_flight": t_final,
		"iterations": iterations,
	}

## SPEC §7.2 acceleration: gravity + quadratic drag a = -k*|v|*v (still air).
static func acceleration(vel: Vector3, data: WeaponData) -> Vector3:
	return data.gravity_vector() - vel * (data.projectile_drag_k * vel.length())

## One semi-implicit Euler step (SPEC §7.2): v += a*dt, then p += v*dt.
## Returns [new_pos, new_vel]. Used by BallisticProjectile.step_sim and by
## headless tests, so test flyouts are the game flyouts.
static func integrate_step(pos: Vector3, vel: Vector3, dt: float, data: WeaponData) -> Array:
	var new_vel: Vector3 = vel + acceleration(vel, data) * dt
	return [pos + new_vel * dt, new_vel]

## Initial projectile velocity (SPEC §7.2): inherits shooter velocity.
static func initial_velocity(shooter_vel: Vector3, dir: Vector3, data: WeaponData) -> Vector3:
	return shooter_vel + dir.normalized() * data.muzzle_velocity_mps

## Convergence direction from a muzzle origin toward the convergence point
## (SPEC §7.1): all four gun lines meet at convergence_m ahead of the
## aircraft CG on the boresight axis. Pure geometry, no ballistics.
static func convergence_dir(muzzle_pos: Vector3, converge_point: Vector3) -> Vector3:
	var d: Vector3 = converge_point - muzzle_pos
	if d.length_squared() < EPS_LEN2:
		return Vector3.ZERO
	return d.normalized()

## Closest distance between two segments (projectile step vs target step).
## Returns [distance, s_on_first, t_on_second] with s,t in 0..1. Standard
## segment-segment closest-point (Ericson, RTCD 5.1.9).
static func segment_segment_closest(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> Array:
	var d1: Vector3 = q1 - p1
	var d2: Vector3 = q2 - p2
	var r: Vector3 = p1 - p2
	var a: float = d1.dot(d1)
	var e: float = d2.dot(d2)
	var f: float = d2.dot(r)
	var s: float = ZERO
	var t: float = ZERO
	if a <= EPS_LEN2 and e <= EPS_LEN2:
		return [r.length(), s, t]
	if a <= EPS_LEN2:
		s = ZERO
		t = clampf(f / e, ZERO, ONE)
	else:
		var c: float = d1.dot(r)
		if e <= EPS_LEN2:
			t = ZERO
			s = clampf(-c / a, ZERO, ONE)
		else:
			var b: float = d1.dot(d2)
			var denom: float = a * e - b * b
			s = clampf((b * f - c * e) / denom, ZERO, ONE) if denom > EPS_LEN2 else ZERO
			t = (b * s + f) / e
			if t < ZERO:
				t = ZERO
				s = clampf(-c / a, ZERO, ONE)
			elif t > ONE:
				t = ONE
				s = clampf((b - c) / a, ZERO, ONE)
	var c1: Vector3 = p1 + d1 * s
	var c2: Vector3 = p2 + d2 * t
	return [(c1 - c2).length(), s, t]

## Segment-sphere hit test (SPEC §7.2): true when the segment comes within
## radius of the sphere center. Returns [hit, closest_distance].
static func segment_sphere_hit(a: Vector3, b: Vector3, center: Vector3, radius: float) -> Array:
	var ab: Vector3 = b - a
	var len2: float = ab.dot(ab)
	var t: float = ZERO
	if len2 > EPS_LEN2:
		t = clampf((center - a).dot(ab) / len2, ZERO, ONE)
	var closest: Vector3 = a + ab * t
	var dist: float = (center - closest).length()
	return [dist <= radius, dist]
