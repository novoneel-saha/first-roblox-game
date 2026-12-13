--!strict
-- A damped spring for Vector3 values (positions, or angles in degrees).
-- Used for weapon sway and recoil: set a target, push it with impulses, and step it each frame.

export type Spring = {
	position: Vector3,
	velocity: Vector3,
	target: Vector3,
	stiffness: number, -- how hard it pulls toward the target
	damping: number, -- how quickly motion dies out
}

local MAX_SUBSTEP = 1 / 240

local Spring = {}

function Spring.new(stiffness: number, damping: number): Spring
	return {
		position = Vector3.zero,
		velocity = Vector3.zero,
		target = Vector3.zero,
		stiffness = stiffness,
		damping = damping,
	}
end

function Spring.impulse(spring: Spring, velocity: Vector3)
	spring.velocity += velocity
end

function Spring.step(spring: Spring, deltaTime: number): Vector3
	-- Small fixed substeps keep stiff springs stable at low frame rates.
	local steps = math.max(1, math.ceil(deltaTime / MAX_SUBSTEP))
	local h = deltaTime / steps
	for _ = 1, steps do
		local acceleration = (spring.target - spring.position) * spring.stiffness - spring.velocity * spring.damping
		spring.velocity += acceleration * h
		spring.position += spring.velocity * h
	end
	return spring.position
end

return Spring
