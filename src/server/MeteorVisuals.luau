--!strict
-- Builds the 3D model of a meteor type (also reused, smaller, for the rock carried on the player's back).
-- Visuals only: never shows the internal GooberName anywhere.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeteorConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MeteorConfig"))

local MeteorVisuals = {}

local BASE_RADIUS = 2.4 -- studs at scale 1
local A = CFrame.Angles

local function add(model: Model, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, transparency: number?): Part
	local p = Instance.new("Part")
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local BLOCK = Enum.PartType.Block
local BALL = Enum.PartType.Ball

-- Evenly distributed directions on a sphere (upper-biased for spikes).
local function sphereDirs(n: number): { Vector3 }
	local dirs = {}
	for i = 0, n - 1 do
		local y = 1 - (i / (n - 1)) * 1.7 -- skip the bottom
		local radius = math.sqrt(math.max(1 - y * y, 0))
		local theta = i * 2.39996
		table.insert(dirs, Vector3.new(math.cos(theta) * radius, y, math.sin(theta) * radius))
	end
	return dirs
end

local builders: { [string]: (Model, number, MeteorConfig.Meteor) -> Part } = {}

builders.Boulder = function(model, r, cfg)
	local body = add(model, BLOCK, Vector3.new(2 * r, 1.6 * r, 1.8 * r), A(0, 0.4, 0), cfg.Color, cfg.Material)
	add(model, BLOCK, Vector3.new(1.2 * r, 1 * r, 1.1 * r), CFrame.new(0.9 * r, -0.35 * r, 0.5 * r) * A(0.3, 0.8, 0.2), cfg.Color:Lerp(Color3.new(1, 1, 1), 0.12), cfg.Material)
	add(model, BLOCK, Vector3.new(1 * r, 0.9 * r, 1 * r), CFrame.new(-0.8 * r, -0.4 * r, -0.6 * r) * A(0.1, 0.3, 0.4), cfg.Color:Lerp(Color3.new(0, 0, 0), 0.15), cfg.Material)
	for _, o in { Vector3.new(0.3, 0.8, 0.2), Vector3.new(-0.4, 0.7, -0.3), Vector3.new(0.5, 0.6, -0.5) } do
		add(model, BLOCK, Vector3.one * 0.32 * r, CFrame.new(o * r) * A(o.X, o.Z, 0.5), cfg.AccentColor, Enum.Material.SmoothPlastic)
	end
	return body
end

builders.Spiky = function(model, r, cfg)
	local body = add(model, BALL, Vector3.one * 1.8 * r, CFrame.new(), cfg.Color, cfg.Material)
	for _, dir in sphereDirs(11) do
		local pos = dir * 1.25 * r
		add(model, BLOCK, Vector3.new(0.34 * r, 0.34 * r, 1.2 * r), CFrame.lookAt(pos, pos + dir), cfg.AccentColor, Enum.Material.Metal)
	end
	return body
end

builders.Crystal = function(model, r, cfg)
	local body = add(model, BALL, Vector3.one * 1.5 * r, CFrame.new(), cfg.Color, cfg.Material)
	local function crystal(dir: Vector3, length: number)
		local pos = dir.Unit * (0.55 * r + length * r / 2)
		add(model, BLOCK, Vector3.new(0.55 * r, 0.55 * r, length * r), CFrame.lookAt(pos, pos + dir), cfg.AccentColor, Enum.Material.Neon, 0.1)
	end
	crystal(Vector3.new(0, 1, 0), 2)
	for k = 0, 4 do
		local a = k * math.pi * 2 / 5
		crystal(Vector3.new(math.cos(a) * 0.8, 0.9, math.sin(a) * 0.8), 1.5 + (k % 2) * 0.4)
	end
	return body
end

builders.Veined = function(model, r, cfg)
	local rot = A(0, 0.5, 0)
	local body = add(model, BLOCK, Vector3.one * 2 * r, rot, cfg.Color, cfg.Material)
	local c, m = cfg.AccentColor, Enum.Material.Neon
	add(model, BLOCK, Vector3.new(1.7 * r, 0.12 * r, 0.3 * r), rot * CFrame.new(0, 1.0 * r, 0) * A(0, 0.3, 0), c, m)
	add(model, BLOCK, Vector3.new(0.3 * r, 0.12 * r, 1.2 * r), rot * CFrame.new(0.4 * r, 1.0 * r, 0.2 * r) * A(0, -0.4, 0), c, m)
	add(model, BLOCK, Vector3.new(0.12 * r, 1.7 * r, 0.3 * r), rot * CFrame.new(1.0 * r, 0, 0) * A(0.4, 0, 0), c, m)
	add(model, BLOCK, Vector3.new(1.6 * r, 0.3 * r, 0.12 * r), rot * CFrame.new(0, 0.1 * r, 1.0 * r) * A(0, 0, 0.5), c, m)
	add(model, BLOCK, Vector3.new(0.12 * r, 1.3 * r, 0.3 * r), rot * CFrame.new(-1.0 * r, -0.2 * r, 0) * A(-0.5, 0, 0), c, m)
	return body
end

builders.Ringed = function(model, r, cfg)
	local body = add(model, BALL, Vector3.one * 1.8 * r, CFrame.new(), cfg.Color, cfg.Material)
	add(model, Enum.PartType.Cylinder, Vector3.new(0.18 * r, 3.8 * r, 3.8 * r), A(0.35, 0, 0) * A(0, 0, math.pi / 2), cfg.AccentColor, Enum.Material.Neon, 0.25)
	return body
end

builders.Cluster = function(model, r, cfg)
	local body = add(model, BALL, Vector3.one * 1.6 * r, CFrame.new(), cfg.Color, cfg.Material)
	local blobs = {
		{ Vector3.new(1.0, -0.2, 0.3), 1.0 },
		{ Vector3.new(-0.9, -0.3, 0.5), 0.9 },
		{ Vector3.new(0.1, -0.3, -1.0), 1.1 },
		{ Vector3.new(0.2, 0.9, 0.2), 0.8 },
	}
	for i, b in blobs do
		local alt = i % 2 == 0
		add(model, BALL, Vector3.one * b[2] * r, CFrame.new(b[1] * r), if alt then cfg.AccentColor else cfg.Color:Lerp(Color3.new(1, 1, 1), 0.1), if alt then Enum.Material.Neon else cfg.Material)
	end
	return body
end

-- scale: radius multiplier (SizeMultiplier for meteors, smaller for carried rocks).
-- withEffects: glow + particles for types with HasParticles.
function MeteorVisuals.Build(zone: number, id: number, scale: number, withEffects: boolean): Model?
	local cfg = MeteorConfig.Get(zone, id)
	if not cfg then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Meteor"
	local body = (builders[cfg.ShapeStyle] or builders.Boulder)(model, BASE_RADIUS * scale, cfg)
	body.CanCollide = true
	body.Name = "Body"
	model.PrimaryPart = body

	if withEffects and cfg.HasParticles then
		local light = Instance.new("PointLight")
		light.Color = cfg.AccentColor
		light.Range = 10 * scale
		light.Brightness = 1.2
		light.Parent = body

		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Sparkle"
		emitter.Color = ColorSequence.new(cfg.AccentColor)
		emitter.LightEmission = 1
		emitter.Rate = 10
		emitter.Lifetime = NumberRange.new(1, 2)
		emitter.Speed = NumberRange.new(1, 3)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5 * scale), NumberSequenceKeypoint.new(1, 0) })
		emitter.Parent = body
	end
	return model
end

return MeteorVisuals
