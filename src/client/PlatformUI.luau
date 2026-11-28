--!strict
-- Shared cross-platform UI, responsive scaling, Gamepad navigation, and Mobile performance helper.
-- Responsibilities:
-- 1) Responsive UIScale for modals (<900px Mobile -> 0.85 or smaller to always fit with margin & keep X visible).
-- 2) Mobile touch-zone awareness (TouchEnabled / narrow viewport) & ViewportSize change subscriptions.
-- 3) Console / Gamepad modal navigation:
--    - Automatically sets Selectable = true on all modal GuiButtons (including dynamically added ones).
--    - Automatically sets GuiService.SelectedObject to the first selectable button when a modal opens (GamepadEnabled).
--    - Closes the active modal on ButtonB (Circle on PS / B on Xbox).
-- 4) TextScaled + UITextSizeConstraint helper so text never clips on small screens.
-- 5) Mobile particle intensity scaling (0.5x Rate & Emit counts on Touch-only mobile devices).

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local PlatformUI = {}

export type ModalConfig = {
	Name: string,
	Frame: GuiObject,
	IsOpen: () -> boolean,
	Close: () -> (),
	FirstSelectable: (() -> GuiObject?)?,
}

type ModalEntry = {
	Config: ModalConfig,
	OpenOrder: number,
}

local MOBILE_WIDTH_BREAKPOINT = 900
local DEFAULT_MOBILE_MODAL_SCALE = 0.85

local initialized = false
local viewportCallbacks: { (Vector2) -> () } = {}
local cameraConn: RBXScriptConnection? = nil
local viewportConn: RBXScriptConnection? = nil
local modalEntries: { ModalEntry } = {}
local modalOpenCounter = 0

local function getViewportSize(): Vector2
	local cam = workspace.CurrentCamera
	if cam then
		return cam.ViewportSize
	end
	return Vector2.new(1280, 720)
end

function PlatformUI.GetViewportSize(): Vector2
	return getViewportSize()
end

function PlatformUI.IsTouch(): boolean
	return UserInputService.TouchEnabled
end

-- True on phones/tablets without a physical keyboard
function PlatformUI.IsMobileDevice(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- True when layout should use compact Mobile/safe-touch-zone positioning
function PlatformUI.IsMobileLayout(): boolean
	local vp = getViewportSize()
	return UserInputService.TouchEnabled or vp.X < MOBILE_WIDTH_BREAKPOINT
end

function PlatformUI.IsNarrowViewport(): boolean
	return getViewportSize().X < MOBILE_WIDTH_BREAKPOINT
end

function PlatformUI.IsGamepadEnabled(): boolean
	return UserInputService.GamepadEnabled
end

-- Mobile particle multiplier: 0.5x on touch-only mobile devices, 1.0x on PC/Console
function PlatformUI.GetParticleMultiplier(): number
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return 0.5
	end
	return 1.0
end

function PlatformUI.ScaleParticleRate(baseRate: number): number
	return baseRate * PlatformUI.GetParticleMultiplier()
end

function PlatformUI.ScaleEmitCount(baseCount: number): number
	local mult = PlatformUI.GetParticleMultiplier()
	if mult >= 0.999 then
		return baseCount
	end
	return math.max(1, math.floor(baseCount * mult + 0.5))
end

-- Computes responsive UIScale for a modal window:
-- - On screens narrower than 900px (Mobile), caps scale at mobileScale (default 0.85)
--   and further scales down if needed so the modal + its X button always fit with margin.
function PlatformUI.GetModalScale(baseWidth: number?, baseHeight: number?, mobileScale: number?): number
	local vp = getViewportSize()
	local targetCap = if vp.X < MOBILE_WIDTH_BREAKPOINT then (mobileScale or DEFAULT_MOBILE_MODAL_SCALE) else 1.0

	local fitScale = 1.0
	if baseWidth and baseWidth > 0 then
		local sx = (vp.X - 28) / baseWidth
		fitScale = math.min(fitScale, sx)
	end
	if baseHeight and baseHeight > 0 then
		local sy = (vp.Y - 36) / baseHeight
		fitScale = math.min(fitScale, sy)
	end

	return math.clamp(math.min(targetCap, fitScale), 0.5, 1.0)
end

-- Ensures a TextLabel/TextButton uses TextScaled = true with a safe UITextSizeConstraint
function PlatformUI.EnsureTextScaled(label: TextLabel | TextButton, maxTextSize: number?, minTextSize: number?)
	local maxSize = maxTextSize or math.max(12, label.TextSize)
	local minSize = minTextSize or math.max(8, math.floor(maxSize * 0.45))
	label.TextScaled = true

	local existing = label:FindFirstChildOfClass("UITextSizeConstraint")
	if existing then
		existing.MaxTextSize = maxSize
		existing.MinTextSize = math.min(minSize, maxSize)
	else
		local constraint = Instance.new("UITextSizeConstraint")
		constraint.MaxTextSize = maxSize
		constraint.MinTextSize = math.min(minSize, maxSize)
		constraint.Parent = label
	end
end

-- Applies TextScaled + UITextSizeConstraint to all existing & future TextLabels/TextButtons in a container
function PlatformUI.ApplyTextScaledTree(root: Instance)
	local function applyOne(inst: Instance)
		if (inst:IsA("TextLabel") or inst:IsA("TextButton")) and inst.Text ~= "" then
			if not inst.TextScaled then
				PlatformUI.EnsureTextScaled(inst, math.max(12, inst.TextSize))
			elseif not inst:FindFirstChildOfClass("UITextSizeConstraint") then
				PlatformUI.EnsureTextScaled(inst, math.max(24, inst.TextSize))
			end
		end
	end

	for _, desc in root:GetDescendants() do
		applyOne(desc)
	end
	root.DescendantAdded:Connect(applyOne)
end

-- Ensures every GuiButton inside a modal has Selectable = true (for Console/Gamepad D-Pad navigation)
function PlatformUI.MakeSelectableTree(root: Instance)
	local function markSelectable(inst: Instance)
		if inst:IsA("GuiButton") or inst:IsA("TextBox") then
			if inst.Name ~= "Backdrop" then
				inst.Selectable = true
			end
		end
	end

	for _, desc in root:GetDescendants() do
		markSelectable(desc)
	end
	root.DescendantAdded:Connect(markSelectable)
end

local function isEffectivelyVisible(obj: GuiObject, stopAt: Instance): boolean
	local cur: Instance? = obj
	while cur and cur ~= stopAt do
		if cur:IsA("GuiObject") and not cur.Visible then
			return false
		end
		cur = cur.Parent
	end
	return true
end

local function findFirstSelectableButton(root: GuiObject): GuiObject?
	local fallbackClose: GuiObject? = nil
	for _, desc in root:GetDescendants() do
		if (desc:IsA("GuiButton") or desc:IsA("TextBox")) and desc.Name ~= "Backdrop" then
			if desc.Visible and desc.Active and isEffectivelyVisible(desc, root) then
				desc.Selectable = true
				if string.find(string.lower(desc.Name), "close") then
					if not fallbackClose then
						fallbackClose = desc
					end
				else
					return desc
				end
			end
		end
	end
	return fallbackClose
end

-- Registers a modal window for automatic Gamepad focus (SelectedObject) & ButtonB closing
function PlatformUI.RegisterModal(config: ModalConfig): { OnOpened: () -> (), OnClosed: () -> () }
	PlatformUI.MakeSelectableTree(config.Frame)
	PlatformUI.ApplyTextScaledTree(config.Frame)

	local entry: ModalEntry = {
		Config = config,
		OpenOrder = 0,
	}
	table.insert(modalEntries, entry)

	local function onOpened()
		modalOpenCounter += 1
		entry.OpenOrder = modalOpenCounter
		if UserInputService.GamepadEnabled then
			task.defer(function()
				if not config.IsOpen() or not config.Frame.Visible then
					return
				end
				local target: GuiObject? = nil
				if config.FirstSelectable then
					target = config.FirstSelectable()
				end
				if not (target and target.Parent and target.Visible) then
					target = findFirstSelectableButton(config.Frame)
				end
				if target then
					target.Selectable = true
					GuiService.SelectedObject = target
				end
			end)
		end
	end

	local function onClosed()
		entry.OpenOrder = 0
		local sel = GuiService.SelectedObject
		if sel and (sel == config.Frame or sel:IsDescendantOf(config.Frame)) then
			GuiService.SelectedObject = nil
		end
	end

	return {
		OnOpened = onOpened,
		OnClosed = onClosed,
	}
end

-- Subscribes to viewport size changes (fires immediately with current ViewportSize)
function PlatformUI.BindViewportChanged(callback: (Vector2) -> ())
	table.insert(viewportCallbacks, callback)
	callback(getViewportSize())
end

local function notifyViewportChanged()
	local vp = getViewportSize()
	for _, cb in viewportCallbacks do
		cb(vp)
	end
end

local function hookCamera(cam: Camera?)
	if viewportConn then
		viewportConn:Disconnect()
		viewportConn = nil
	end
	if cam then
		viewportConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(notifyViewportChanged)
		notifyViewportChanged()
	end
end

-- On Mobile devices, also reduce ambient ParticleEmitter rates in workspace by 0.5x
local function initMobileWorldParticleScaling()
	if not PlatformUI.IsMobileDevice() then
		return
	end

	local function scaleEmitter(inst: Instance)
		if inst:IsA("ParticleEmitter") then
			if inst:GetAttribute("_MobileRateScaled") then
				return
			end
			inst:SetAttribute("_MobileRateScaled", true)
			if inst.Rate > 0 then
				inst.Rate = inst.Rate * 0.5
			end
		end
	end

	for _, desc in workspace:GetDescendants() do
		scaleEmitter(desc)
	end
	workspace.DescendantAdded:Connect(scaleEmitter)
end

function PlatformUI.Init()
	if initialized then
		return
	end
	initialized = true

	-- Enable Roblox's built-in Gamepad UI selection when a controller is connected
	GuiService.AutoSelectGuiEnabled = true

	hookCamera(workspace.CurrentCamera)
	cameraConn = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		hookCamera(workspace.CurrentCamera)
	end)

	-- Global Gamepad ButtonB (Circle on PS / B on Xbox) closes the topmost open modal
	UserInputService.InputBegan:Connect(function(input: InputObject, _gameProcessed: boolean)
		if input.KeyCode ~= Enum.KeyCode.ButtonB then
			return
		end

		local topEntry: ModalEntry? = nil
		for _, entry in modalEntries do
			if entry.Config.IsOpen() then
				if not topEntry or entry.OpenOrder >= topEntry.OpenOrder then
					topEntry = entry
				end
			end
		end

		if topEntry then
			topEntry.Config.Close()
			local sel = GuiService.SelectedObject
			if sel and (sel == topEntry.Config.Frame or sel:IsDescendantOf(topEntry.Config.Frame)) then
				GuiService.SelectedObject = nil
			end
		end
	end)

	initMobileWorldParticleScaling()
end

return PlatformUI
