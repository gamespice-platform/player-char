class_name GSPlayerRagdollMath
extends RefCounted

## Small pure helpers for building a ragdoll from a skeleton's points.

# Reused by [method crossing], so a cast allocates no query.
static var _ray := PhysicsRayQueryParameters3D.new()


## The average of [param list], or [param fallback] when it is empty.
static func mean(list: Array, fallback: Vector3) -> Vector3:
	if list.is_empty():
		return fallback
	var sum := Vector3.ZERO
	for p: Vector3 in list:
		sum += p
	return sum / float(list.size())


## [param v], or [param fallback] when any component is NaN or infinite.
static func finite_or(v: Vector3, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	return v if is_finite(v.x) and is_finite(v.y) and is_finite(v.z) else fallback


## [param v] as a unit vector, or [param fallback] when it is non-finite, near zero, or so large that its length overflows.
static func unit(v: Vector3, fallback: Vector3) -> Vector3:
	if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)):
		return fallback
	var big := maxf(absf(v.x), maxf(absf(v.y), absf(v.z)))
	if big < 0.01:
		return fallback
	return (v / big).normalized()


## [param b] orthonormalised, or the identity when it is non-finite or has collapsed (a zero-scaled node gives NaN).
static func ortho(b: Basis) -> Basis:
	for v: Vector3 in [b.x, b.y, b.z]:
		if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)):
			return Basis.IDENTITY
	if b.x.length_squared() < 0.000001 or b.y.length_squared() < 0.000001 or b.z.length_squared() < 0.000001 or absf(b.determinant()) < 0.000001:
		return Basis.IDENTITY
	return b.orthonormalized()


## A basis whose Y runs along [param along], with Z as near [param forward] as that allows.
static func basis_along(along: Vector3, forward: Vector3) -> Basis:
	var y := along.normalized() if along.length_squared() > 0.0001 else Vector3.DOWN
	var z := forward - y * forward.dot(y)
	if z.length_squared() < 0.0001:
		z = Vector3.RIGHT.cross(y)
	z = z.normalized()
	var x := y.cross(z).normalized()
	return Basis(x, y, z)


## [param x], or [param fallback] when it is NaN or infinite.
static func finite_float(x: float, fallback: float = 0.0) -> float:
	return x if is_finite(x) else fallback


## The value [param q] (0 to 1) of the way up the sorted [param values].
static func quantile(values: Array[float], q: float) -> float:
	values.sort()
	return values[clampi(int(q * float(values.size() - 1)), 0, values.size() - 1)]


## The box round skin points, the outer 5 % (3 % in height) trimmed off. A leg keeps all of its points: the boot is
## the tail of the leg's points, and boxed round the middle nine tenths the toe and heel lay through the floor.
static func trimmed_bounds(xs: Array[float], ys: Array[float], zs: Array[float], whole: bool) -> AABB:
	var cut := 0.0 if whole else 0.05
	var cut_y := 0.0 if whole else 0.03
	var lo := Vector3(quantile(xs, cut), quantile(ys, cut_y), quantile(zs, cut))
	var hi := Vector3(quantile(xs, 1.0 - cut), quantile(ys, 1.0 - cut_y), quantile(zs, 1.0 - cut))
	return AABB(lo, hi - lo)


## What lies between [param a] and [param b], found from either end (see [method GSPlayerRagdoll.crossing]).
## It is here so [GSPlayerRagdoll]'s base scripts need not name the class built on them, which would make
## Godot compile the whole chain twice.
# hot-script: only two engine ray casts, no arithmetic of its own to port
static func crossing(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, mask: int) -> Dictionary:  # perf-lint: allow untyped_array intersect_ray returns an untyped Dictionary
	_ray.from = a
	_ray.to = b
	_ray.collision_mask = mask
	var hit := space.intersect_ray(_ray)
	if hit.is_empty():
		_ray.from = b
		_ray.to = a
		hit = space.intersect_ray(_ray)
	return hit
