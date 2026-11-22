--!strict
-- Shared blocky Minecraft-style voxel pickaxe builder for both equippable Tools and ViewportFrame icons.
local PickaxeConfig = require(script.Parent.PickaxeConfig)

type Theme = {
	MainColor: Color3,
	TipColor: Color3,
	CollarColor: Color3,
	HeadMaterial: Enum.Material,
	CollarMaterial: Enum.Material,
}

local M = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local SHAFT_COLOR = rgb(112, 74, 44)
local SHAFT_ACCENT_COLOR = rgb(78, 48, 28)

local THEMES: { [string]: Theme } = {
	["Wood Pickaxe"] = {
		MainColor = rgb(198, 146, 86),
		TipColor = rgb(218, 168, 108),
		CollarColor = rgb(168, 118, 66),
		HeadMaterial = M.SmoothPlastic,
		CollarMaterial = M.SmoothPlastic,
	},
	["Stone Pickaxe"] = {
		MainColor = rgb(142, 148, 158),
		TipColor = rgb(168, 174, 184),
		CollarColor = rgb(110, 116, 128),
		HeadMaterial = M.SmoothPlastic,
		CollarMaterial = M.SmoothPlastic,
	},
	["Iron Pickaxe"] = {
		MainColor = rgb(212, 220, 232),
		TipColor = rgb(238, 244, 252),
		CollarColor = rgb(162, 172, 188),
		HeadMaterial = M.Metal,
		CollarMaterial = M.Metal,
	},
	["Crystal Pickaxe"] = {
		MainColor = rgb(68, 228, 255),
		TipColor = rgb(155, 248, 255),
		CollarColor = rgb(44, 162, 224),
		HeadMaterial = M.Neon,
		CollarMaterial = M.SmoothPlastic,
	},
	["Cosmic Pickaxe"] = {
		MainColor = rgb(186, 74, 255),
		TipColor = rgb(236, 134, 255),
		CollarColor = rgb(108, 42, 188),
		HeadMaterial = M.Neon,
		CollarMaterial = M.SmoothPlastic,
	},
}

type SegmentDef = {
	Name: string,
	Size: Vector3,
	Offset: Vector3,
	Role: "Accent" | "Collar" | "Main" | "Tip",
}

-- 7-segment stepped/curved voxel head in the Y-Z plane (front blade points along -Z, shaft along +Y)
local SEGMENTS: { SegmentDef } = {
	-- Handle accents
	{ Name = "Pommel", Size = Vector3.new(0.30, 0.22, 0.30), Offset = Vector3.new(0, -1.24, 0), Role = "Accent" },
	{ Name = "Binding", Size = Vector3.new(0.34, 0.16, 0.34), Offset = Vector3.new(0, 0.99, 0), Role = "Accent" },
	-- Curved voxel head (7 segments)
	{ Name = "HeadCenter", Size = Vector3.new(0.40, 0.40, 0.44), Offset = Vector3.new(0, 1.28, 0), Role = "Collar" },
	{ Name = "BladeFrontInner", Size = Vector3.new(0.34, 0.38, 0.44), Offset = Vector3.new(0, 1.22, -0.42), Role = "Main" },
	{ Name = "BladeBackInner", Size = Vector3.new(0.34, 0.38, 0.44), Offset = Vector3.new(0, 1.22, 0.42), Role = "Main" },
	{ Name = "BladeFrontMid", Size = Vector3.new(0.30, 0.36, 0.40), Offset = Vector3.new(0, 0.99, -0.80), Role = "Main" },
	{ Name = "BladeBackMid", Size = Vector3.new(0.30, 0.36, 0.40), Offset = Vector3.new(0, 0.99, 0.80), Role = "Main" },
	{ Name = "BladeFrontTip", Size = Vector3.new(0.22, 0.36, 0.30), Offset = Vector3.new(0, 0.67, -1.10), Role = "Tip" },
	{ Name = "BladeBackTip", Size = Vector3.new(0.22, 0.36, 0.30), Offset = Vector3.new(0, 0.67, 1.10), Role = "Tip" },
}

local function resolveTheme(name: string): Theme
	return THEMES[name] or THEMES[PickaxeConfig.Default]
end

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material, anchored: boolean): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = anchored
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function populateParts(container: Instance, name: string, anchored: boolean): Part
	local theme = resolveTheme(name)

	local handle = makePart("Handle", Vector3.new(0.26, 2.65, 0.26), SHAFT_COLOR, M.SmoothPlastic, anchored)
	handle.CFrame = CFrame.identity
	handle.Parent = container

	for _, seg in SEGMENTS do
		local color: Color3
		local material: Enum.Material
		if seg.Role == "Accent" then
			color = SHAFT_ACCENT_COLOR
			material = M.SmoothPlastic
		elseif seg.Role == "Collar" then
			color = theme.CollarColor
			material = theme.CollarMaterial
		elseif seg.Role == "Tip" then
			color = theme.TipColor
			material = theme.HeadMaterial
		else
			color = theme.MainColor
			material = theme.HeadMaterial
		end

		local part = makePart(seg.Name, seg.Size, color, material, anchored)
		part.CFrame = handle.CFrame * CFrame.new(seg.Offset)
		part.Parent = container

		if not anchored then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = part
		end
	end

	return handle
end

local PickaxeModel = {}

function PickaxeModel.CreateTool(name: string): Tool
	local tool = Instance.new("Tool")
	tool.Name = name
	tool.ToolTip = name
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	-- Grip holds the lower shaft vertically with a slight forward tilt, front blade (-Z) aimed at the target
	tool.Grip = CFrame.new(0, -0.78, 0) * CFrame.Angles(math.rad(12), 0, 0)
	populateParts(tool, name, false)
	return tool
end

function PickaxeModel.CreatePreviewModel(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local handle = populateParts(model, name, true)
	model.PrimaryPart = handle
	return model
end

return PickaxeModel
