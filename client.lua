-- KP Client combined LocalScript (with left-corner toggle + previous-run cleanup)

-- Cleanup previous instance if present (so re-running removes old UI)
if getgenv and getgenv().KPClientController then
	pcall(function()
		local prev = getgenv().KPClientController
		if prev.ToggleGui and prev.ToggleGui.Parent then
			prev.ToggleGui:Destroy()
		end
		if prev.WindowRef and type(prev.WindowRef.Destroy) == "function" then
			pcall(function() prev.WindowRef:Destroy() end)
		end
	end)
	getgenv().KPClientController = nil
end

-- Loader for Fluent
local ok, Library = pcall(function()
	return loadstring(game:HttpGet("https://github.com/dawid-scripts/Fluent/releases/latest/download/main.lua"))()
end)
if not ok or not Library then
	warn("Failed to load Fluent UI library.")
	return
end

-- Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- Character refs
local HRP, Humanoid
local function updateCharacterRefs()
	local char = LocalPlayer.Character
	Humanoid = char and char:FindFirstChildOfClass("Humanoid")
	HRP = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
end
updateCharacterRefs()
LocalPlayer.CharacterAdded:Connect(function()
	task.wait(0.1)
	updateCharacterRefs()
end)

-- Saved states
local saved = {
	lighting = {
		Ambient = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		Brightness = Lighting.Brightness,
		FogStart = Lighting.FogStart,
		FogEnd = Lighting.FogEnd,
	},
	parts = {},
	effects = {},
	player = {
		walkspeed = nil,
		fov = Camera.FieldOfView,
		cameraType = Camera.CameraType,
		cameraSubject = Camera.CameraSubject,
	},
}

local function savePartProps(part)
	if saved.parts[part] then return end
	local t = {}
	if part:IsA("BasePart") then
		t.Material = part.Material
		t.Transparency = part.Transparency
		local ok, v = pcall(function() return part.LocalTransparencyModifier end)
		if ok then t.LocalTransparencyModifier = v end
		if part:IsA("MeshPart") then t.TextureID = part.TextureID end
	end
	saved.parts[part] = t
end

local function restoreParts()
	for part, props in pairs(saved.parts) do
		if part and part.Parent then
			pcall(function()
				if props.Material then part.Material = props.Material end
				if props.Transparency then part.Transparency = props.Transparency end
				if props.LocalTransparencyModifier then part.LocalTransparencyModifier = props.LocalTransparencyModifier end
				if props.TextureID and part:IsA("MeshPart") then part.TextureID = props.TextureID end
			end)
		end
	end
	saved.parts = {}
end

-- Useful colors / constants
local Colors = {
	Blue = Color3.fromRGB(115, 159, 255),
	Red = Color3.fromRGB(255, 115, 115),
	Green = Color3.fromRGB(140, 255, 140),
	Yellow = Color3.fromRGB(255, 242, 140),
	Black = Color3.fromRGB(10,10,10),
}

-- World / rendering features
local skyState = { enabled = false, color = "Blue", origAmbient = Lighting.Ambient, origOutdoor = Lighting.OutdoorAmbient }
local function applySkyColor(c3) Lighting.Ambient = c3; Lighting.OutdoorAmbient = c3 end

local noDetailedState = { enabled = false }
local function enableNoDetailed()
	if noDetailedState.enabled then return end
	noDetailedState.enabled = true
	for _, v in ipairs(workspace:GetDescendants()) do
		if v:IsA("BasePart") then
			savePartProps(v)
			pcall(function()
				v.Material = Enum.Material.SmoothPlastic
				if v:IsA("MeshPart") then v.TextureID = "" end
			end)
		elseif v:IsA("Decal") or v:IsA("Texture") then
			savePartProps(v)
			pcall(function() v.Transparency = 1 end)
		elseif v:IsA("SpecialMesh") then
			local parent = v.Parent
			if parent and parent:IsA("BasePart") then
				savePartProps(parent)
				pcall(function() v.MeshId = "" end)
			end
		end
	end
end
local function disableNoDetailed()
	if not noDetailedState.enabled then return end
	noDetailedState.enabled = false
	restoreParts()
end

local noFogState = { enabled = false }
local function enableNoFog()
	if noFogState.enabled then return end
	noFogState.enabled = true
	saved.lighting.FogStart = Lighting.FogStart
	saved.lighting.FogEnd = Lighting.FogEnd
	Lighting.FogStart = 0
	Lighting.FogEnd = 1e6
end
local function disableNoFog()
	if not noFogState.enabled then return end
	noFogState.enabled = false
	Lighting.FogStart = saved.lighting.FogStart or 0
	Lighting.FogEnd = saved.lighting.FogEnd or 100000
end

local fullbrightState = { enabled = false, saved = {} }
local function enableFullbright()
	if fullbrightState.enabled then return end
	fullbrightState.enabled = true
	fullbrightState.saved.Ambient = Lighting.Ambient
	fullbrightState.saved.OutdoorAmbient = Lighting.OutdoorAmbient
	fullbrightState.saved.Brightness = Lighting.Brightness
	Lighting.Ambient = Color3.new(1,1,1)
	Lighting.OutdoorAmbient = Color3.new(1,1,1)
	Lighting.Brightness = 2
end
local function disableFullbright()
	if not fullbrightState.enabled then return end
	fullbrightState.enabled = false
	Lighting.Ambient = fullbrightState.saved.Ambient or Color3.new(0.5,0.5,0.5)
	Lighting.OutdoorAmbient = fullbrightState.saved.OutdoorAmbient or Color3.new(0.5,0.5,0.5)
	Lighting.Brightness = fullbrightState.saved.Brightness or 1
end

local no3DState = { enabled = false }
local function enableNo3DRender()
	if no3DState.enabled then return end
	no3DState.enabled = true
	local cce = Instance.new("ColorCorrectionEffect")
	cce.Name = "KP_No3D_ColorCorrection"
	cce.TintColor = Color3.new(1,1,1)
	cce.Saturation = -1
	cce.Brightness = 0.5
	cce.Parent = Lighting
	saved.effects.cce = cce
	for _, p in ipairs(workspace:GetDescendants()) do
		if p:IsA("BasePart") then
			savePartProps(p)
			pcall(function() p.LocalTransparencyModifier = 1 end)
		end
	end
end
local function disableNo3DRender()
	if not no3DState.enabled then return end
	no3DState.enabled = false
	if saved.effects.cce and saved.effects.cce.Parent then
		saved.effects.cce:Destroy()
		saved.effects.cce = nil
	end
	restoreParts()
end

-- Chunk render (client local)
local chunkState = {
	enabled = false,
	folder = nil,
	parts = {},
	size = 256,
	opacity = 0.45,
	grid = 3,
	heartbeatConnection = nil,
	gray = false, -- if true make chunks gray
}
local function isPointInsidePart(part, point)
	local relative = part.CFrame:PointToObjectSpace(point)
	local sx, sy, sz = part.Size.X/2, part.Size.Y/2, part.Size.Z/2
	return math.abs(relative.X) <= sx and math.abs(relative.Y) <= sy and math.abs(relative.Z) <= sz
end
local function spawnChunkGrid()
	if not HRP then updateCharacterRefs() end
	if not HRP then return end
	local hrp = HRP
	if not chunkState.folder or not chunkState.folder.Parent then
		chunkState.folder = Instance.new("Folder")
		chunkState.folder.Name = "KP_Chunks"
		chunkState.folder.Parent = workspace
	end
	for _, c in ipairs(chunkState.folder:GetChildren()) do c:Destroy() end
	chunkState.parts = {}
	local center = hrp.Position
	local half = math.floor(chunkState.grid/2)
	local size = chunkState.size
	for x = -half, half do
		for z = -half, half do
			local part = Instance.new("Part")
			part.Anchored = true
			part.CanCollide = false
			part.Size = Vector3.new(size, size*3, size)
			part.CFrame = CFrame.new(center + Vector3.new(x * size, size, z * size))
			part.Transparency = 1 - (1 - chunkState.opacity)
			part.Material = Enum.Material.Glass
			if chunkState.gray then
				part.Color = Color3.fromRGB(120,120,120)
				part.Material = Enum.Material.SmoothPlastic
			end
			part.CastShadow = false
			part.Name = "KPChunk"
			part.Parent = chunkState.folder
			table.insert(chunkState.parts, part)
		end
	end
end
local function startChunkHeartbeat()
	if chunkState.heartbeatConnection then return end
	chunkState.heartbeatConnection = RunService.RenderStepped:Connect(function()
		if not HRP then updateCharacterRefs() end
		if not HRP then return end
		for i = #chunkState.parts, 1, -1 do
			local p = chunkState.parts[i]
			if not p or not p.Parent then
				table.remove(chunkState.parts, i)
			else
				if isPointInsidePart(p, HRP.Position) then
					spawn(function()
						for t = p.Transparency, 1, 0.05 do
							if not p or not p.Parent then break end
							p.Transparency = math.min(1, t + 0.05)
							wait(0.02)
						end
						if p and p.Parent then p:Destroy() end
					end)
				end
			end
		end
	end)
end
local function stopChunkHeartbeat()
	if chunkState.heartbeatConnection then
		chunkState.heartbeatConnection:Disconnect()
		chunkState.heartbeatConnection = nil
	end
end
local function enableChunkRender(gray)
	if chunkState.enabled then return end
	chunkState.enabled = true
	chunkState.gray = not not gray
	spawnChunkGrid()
	startChunkHeartbeat()
end
local function disableChunkRender()
	if not chunkState.enabled then return end
	chunkState.enabled = false
	if chunkState.folder and chunkState.folder.Parent then
		chunkState.folder:Destroy()
		chunkState.folder = nil
	end
	stopChunkHeartbeat()
end

local lessDetailedState = { enabled = false }
local perfState = { enabled = false }
local function enableLessDetailedChunk()
	if lessDetailedState.enabled then return end
	lessDetailedState.enabled = true
	enableChunkRender()
	enableNoDetailed()
end
local function disableLessDetailedChunk()
	if not lessDetailedState.enabled then return end
	lessDetailedState.enabled = false
	disableChunkRender()
	disableNoDetailed()
end

local function enablePerformanceRendering()
	if perfState.enabled then return end
	perfState.enabled = true
	chunkState.size = 384
	chunkState.opacity = 0.6
	enableNoDetailed()
	enableChunkRender()
end
local function disablePerformanceRendering()
	if not perfState.enabled then return end
	perfState.enabled = false
	chunkState.size = 256
	chunkState.opacity = 0.45
	disableChunkRender()
	disableNoDetailed()
end

-- Player features
local espState = { enabled = false, guis = {} }
local function createESPForPlayer(player)
	if not player.Character then return end
	local head = player.Character:FindFirstChild("Head") or player.Character:FindFirstChild("HumanoidRootPart")
	if not head then return end
	local bg = Instance.new("BillboardGui")
	bg.Name = "KP_ESP"
	bg.Adornee = head
	bg.AlwaysOnTop = true
	bg.Size = UDim2.fromOffset(180, 40)
	bg.StudsOffset = Vector3.new(0, 2.5, 0)
	bg.Parent = LocalPlayer:WaitForChild("PlayerGui")
	local label = Instance.new("TextLabel", bg)
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 14
	label.TextColor3 = Color3.new(1,1,1)
	label.TextStrokeTransparency = 0.6
	label.Text = player.Name
	return bg, label
end

local function updateESP()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr == LocalPlayer then
		else
			if espState.enabled then
				if not espState.guis[plr] then
					local bg, label = createESPForPlayer(plr)
					if bg then espState.guis[plr] = {gui = bg, label = label} end
				end
			else
				if espState.guis[plr] then
					local entry = espState.guis[plr]
					if entry.gui and entry.gui.Parent then entry.gui:Destroy() end
					espState.guis[plr] = nil
				end
			end
		end
	end
end

local espConnection
local function startESPHeartbeat()
	if espConnection then return end
	espConnection = RunService.RenderStepped:Connect(function()
		for plr, data in pairs(espState.guis) do
			if not plr.Character or not data.gui or not data.label then
				if data.gui and data.gui.Parent then data.gui:Destroy() end
				espState.guis[plr] = nil
			else
				local hum = plr.Character:FindFirstChildOfClass("Humanoid")
				local root = plr.Character:FindFirstChild("HumanoidRootPart") or plr.Character:FindFirstChild("Head")
				local dist = root and HRP and (root.Position - HRP.Position).Magnitude or 0
				local health = hum and math.floor(hum.Health) or 0
				data.label.Text = string.format("%s\nHP: %d  Dist: %d", plr.Name, health, math.floor(dist))
			end
		end
	end)
end
local function stopESPHeartbeat()
	if espConnection then
		espConnection:Disconnect()
		espConnection = nil
	end
end

local chamState = { enabled = false, highlights = {} }
local function enableChams()
	if chamState.enabled then return end
	chamState.enabled = true
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and plr ~= LocalPlayer then
			local h = Instance.new("Highlight")
			h.Name = "KP_Cham"
			h.Adornee = plr.Character
			h.FillColor = Color3.fromRGB(255, 0, 255)
			h.OutlineColor = Color3.fromRGB(0,0,0)
			h.Parent = workspace
			chamState.highlights[plr] = h
		end
	end
end
local function disableChams()
	if not chamState.enabled then return end
	chamState.enabled = false
	for p,h in pairs(chamState.highlights) do
		if h and h.Parent then h:Destroy() end
	end
	chamState.highlights = {}
end

-- Speed
local speedState = { enabled = false, value = 16, orig = nil }
local function applySpeed(val)
	speedState.value = val
	if Humanoid then
		if not speedState.orig then speedState.orig = Humanoid.WalkSpeed end
		Humanoid.WalkSpeed = val
	end
end
local function restoreSpeed()
	if Humanoid and speedState.orig then
		Humanoid.WalkSpeed = speedState.orig
		speedState.orig = nil
	end
end

-- NoAnimations
local noAnimState = { enabled = false }
local function stripAnimationsFromCharacter(char)
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	for _, anim in ipairs(hum:GetPlayingAnimationTracks()) do
		pcall(function() anim:Stop() end)
	end
	for _, a in ipairs(hum:GetChildren()) do
		if a:IsA("Animator") then
			pcall(function() a:Destroy() end)
		end
	end
end
local function enableNoAnimations()
	if noAnimState.enabled then return end
	noAnimState.enabled = true
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then stripAnimationsFromCharacter(plr.Character) end
	end
	noAnimState.conn = Players.PlayerAdded:Connect(function(p)
		p.CharacterAdded:Connect(function(c) stripAnimationsFromCharacter(c) end)
	end)
end
local function disableNoAnimations()
	if not noAnimState.enabled then return end
	noAnimState.enabled = false
	if noAnimState.conn then noAnimState.conn:Disconnect(); noAnimState.conn = nil end
end

-- Spin
local spinState = { enabled = false, speed = 100 }
local spinConn
local function startSpin()
	if spinConn then return end
	spinConn = RunService.RenderStepped:Connect(function(dt)
		if HRP and spinState.enabled then
			local ang = math.rad(spinState.speed * dt)
			HRP.CFrame = HRP.CFrame * CFrame.Angles(0, ang, 0)
		end
	end)
end
local function stopSpin()
	if spinConn then spinConn:Disconnect(); spinConn = nil end
end

-- Zoom (FieldOfView manipulation)
local zoomState = { enabled = false, fov = Camera.FieldOfView }
local function enableZoom()
	if zoomState.enabled then return end
	zoomState.enabled = true
	zoomState.fov = Camera.FieldOfView
	Camera.FieldOfView = 120
end
local function disableZoom()
	if not zoomState.enabled then return end
	zoomState.enabled = false
	Camera.FieldOfView = zoomState.fov or saved.player.fov or 70
end

-- Freecam (basic)
local freecamState = { enabled = false, prev = nil, speed = 1 }
local freecamConn
local freecamInput = { forward = 0, right = 0, up = 0, yaw = 0, pitch = 0 }
local function enableFreecam()
	if freecamState.enabled then return end
	freecamState.enabled = true
	freecamState.prev = { CameraType = Camera.CameraType, CameraSubject = Camera.CameraSubject }
	Camera.CameraType = Enum.CameraType.Scriptable
	freecamState.pos = Camera.CFrame.Position
	freecamState.rot = Camera.CFrame - Camera.CFrame.Position
	local function onInputBegan(input)
		if input.UserInputType == Enum.UserInputType.Keyboard then
			local kc = input.KeyCode
			if kc == Enum.KeyCode.W then freecamInput.forward = 1 end
			if kc == Enum.KeyCode.S then freecamInput.forward = -1 end
			if kc == Enum.KeyCode.A then freecamInput.right = -1 end
			if kc == Enum.KeyCode.D then freecamInput.right = 1 end
			if kc == Enum.KeyCode.Space then freecamInput.up = 1 end
			if kc == Enum.KeyCode.LeftShift then freecamInput.up = -1 end
		end
	end
	local function onInputEnded(input)
		if input.UserInputType == Enum.UserInputType.Keyboard then
			local kc = input.KeyCode
			if kc == Enum.KeyCode.W or kc == Enum.KeyCode.S then freecamInput.forward = 0 end
			if kc == Enum.KeyCode.A or kc == Enum.KeyCode.D then freecamInput.right = 0 end
			if kc == Enum.KeyCode.Space or kc == Enum.KeyCode.LeftShift then freecamInput.up = 0 end
		end
	end
	local function onMouseMove(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			freecamInput.yaw = -input.Delta.X * 0.002
			freecamInput.pitch = -input.Delta.Y * 0.002
		end
	end
	freecamState.binds = {
		UserInputService.InputBegan:Connect(onInputBegan),
		UserInputService.InputEnded:Connect(onInputEnded),
		UserInputService.InputChanged:Connect(onMouseMove),
	}
	freecamState.step = RunService.RenderStepped:Connect(function(dt)
		local cf = Camera.CFrame
		local look = cf - cf.Position
		if freecamInput.yaw ~= 0 or freecamInput.pitch ~= 0 then
			local angY = freecamInput.yaw
			local angX = freecamInput.pitch
			look = look * CFrame.Angles(angX, angY, 0)
			freecamInput.yaw = 0
			freecamInput.pitch = 0
		end
		local move = Vector3.new(freecamInput.right, freecamInput.up, freecamInput.forward)
		if move.Magnitude > 0 then
			move = (look * CFrame.new(move)).Position.Unit * freecamState.speed * 50 * dt
			Camera.CFrame = Camera.CFrame + move
		else
			Camera.CFrame = Camera.CFrame
		end
	end)
end
local function disableFreecam()
	if not freecamState.enabled then return end
	freecamState.enabled = false
	if freecamState.step then freecamState.step:Disconnect(); freecamState.step = nil end
	if freecamState.binds then
		for _,c in ipairs(freecamState.binds) do pcall(function() c:Disconnect() end) end
		freecamState.binds = nil
	end
	if freecamState.prev then
		Camera.CameraType = freecamState.prev.CameraType or Enum.CameraType.Custom
		Camera.CameraSubject = freecamState.prev.CameraSubject or LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	end
end

-- Infinite jump
local infJumpState = { enabled = false, conn = nil }
local function enableInfiniteJump()
	if infJumpState.enabled then return end
	infJumpState.enabled = true
	infJumpState.conn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.Space and Humanoid then
			Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end)
end
local function disableInfiniteJump()
	if not infJumpState.enabled then return end
	infJumpState.enabled = false
	if infJumpState.conn then infJumpState.conn:Disconnect(); infJumpState.conn = nil end
end

-- Performance / Anti-lag options
local antiLagState = { enabled = false, mode = "NoMesh" }
local function applyAntiLagMode(mode)
	antiLagState.mode = mode
	if mode == "NoMesh" then
		enableNoDetailed()
		disableChunkRender()
		chunkState.gray = false
	elseif mode == "ChunkRender" then
		disableNoDetailed()
		enableChunkRender(true)
	elseif mode == "Distant Horizons" then
		enableNoDetailed()
		chunkState.size = 512
		chunkState.grid = 9
		enableChunkRender(true)
	elseif mode == "240 FPS Unlocker" then
		pcall(function() if setfpscap then setfpscap(240) end end)
	end
end

local function setChunkDistance(value)
	chunkState.grid = math.clamp(math.floor(value), 1, 64)
	if chunkState.enabled then spawnChunkGrid() end
end

-- UI (Fluent) creation
local window = Library:CreateWindow({
	Title = "KP Client",
	TabWidth = 120,
	Size = UDim2.fromOffset(480, 360),
	TabWidth = 160,
	Acrylic = false,
	Theme = "Dark",
})

-- Tabs
local worldTab = window:AddTab({ Title = "World" })
local renderingTab = window:AddTab({ Title = "Rendering" })
local graphicsTab = window:AddTab({ Title = "Graphics" })
local playerTab = window:AddTab({ Title = "Player" })
local perfTab = window:AddTab({ Title = "Performance" })
local vpnTab = window:AddTab({ Title = "VPN" })

-- World tab
do
	worldTab:AddToggle("SkyChanger", {
		Title = "SkyChanger",
		Default = false,
		Callback = function(on)
			skyState.enabled = on
			if on then applySkyColor(Colors[skyState.color] or Colors.Blue) else Lighting.Ambient = skyState.origAmbient or saved.lighting.Ambient; Lighting.OutdoorAmbient = skyState.origOutdoor or saved.lighting.OutdoorAmbient end
		end,
	})
	worldTab:AddDropdown("SkyColor", {
		Title = "Color",
		Values = { "Blue", "Red", "Green", "Yellow", "Black" },
		Default = 1,
		Callback = function(selected)
			skyState.color = selected
			if skyState.enabled then applySkyColor(Colors[selected] or Colors.Blue) end
		end,
	})
	worldTab:AddToggle("NoDetailed", {
		Title = "NoDetailed",
		Default = false,
		Callback = function(on) if on then enableNoDetailed() else disableNoDetailed() end end,
	})
	worldTab:AddToggle("NoFog", {
		Title = "NoFog",
		Default = false,
		Callback = function(on) if on then enableNoFog() else disableNoFog() end end,
	})
end

-- Rendering tab
do
	renderingTab:AddToggle("Fullbright", {
		Title = "Fullbright",
		Default = false,
		Callback = function(on) if on then enableFullbright() else disableFullbright() end end,
	})
	renderingTab:AddToggle("No3DRender", {
		Title = "No3DRender",
		Default = false,
		Callback = function(on) if on then enableNo3DRender() else disableNo3DRender() end end,
	})
	renderingTab:AddToggle("ChunkRender", {
		Title = "ChunkRender",
		Default = false,
		Callback = function(on) if on then enableChunkRender(false) else disableChunkRender() end end,
	})
	renderingTab:AddToggle("LessDetailedChunkRender", {
		Title = "LessDetailedChunkRender",
		Default = false,
		Callback = function(on) if on then enableChunkRender(false); enableNoDetailed() else disableChunkRender(); disableNoDetailed() end end,
	})
	renderingTab:AddToggle("PerformanceRendering", {
		Title = "Performance Rendering",
		Default = false,
		Callback = function(on) if on then enablePerformanceRendering() else disablePerformanceRendering() end end,
	})
end

-- Graphics tab
do
	graphicsTab:AddToggle("GraphicsModeToggle", {
		Title = "Graphics Mode",
		Default = false,
		Callback = function(on)
			if not on then
				disableNoDetailed()
				disableChunkRender()
			end
		end,
	})
	graphicsTab:AddDropdown("GraphicsModeDropdown", {
		Title = "Mode",
		Values = { "Low", "Medium", "High" },
		Default = 2,
		Callback = function(sel)
			if sel == "Low" then
				enableNoDetailed()
				disableChunkRender()
			elseif sel == "Medium" then
				disableNoDetailed()
				chunkState.size = 256; chunkState.grid = 3; enableChunkRender(false)
			elseif sel == "High" then
				disableNoDetailed()
				disableChunkRender()
			end
		end,
	})
end

-- Player tab
do
	playerTab:AddToggle("ESP", {
		Title = "ESP",
		Default = false,
		Callback = function(on)
			espState.enabled = on
			if on then updateESP(); startESPHeartbeat() else for p,d in pairs(espState.guis) do if d.gui and d.gui.Parent then d.gui:Destroy() end end espState.guis = {}; stopESPHeartbeat() end
		end,
	})

	playerTab:AddToggle("Chams", {
		Title = "Chams",
		Default = false,
		Callback = function(on) if on then enableChams() else disableChams() end end,
	})

	playerTab:AddToggle("SpeedToggle", {
		Title = "Speed",
		Default = false,
		Callback = function(on)
			speedState.enabled = on
			if on then applySpeed(speedState.value or 16) else restoreSpeed() end
		end,
	})
	playerTab:AddDropdown("SpeedDropdown", {
		Title = "WalkSpeed",
		Values = { "16", "32", "50", "100" },
		Default = 1,
		Callback = function(sel)
			local val = tonumber(sel) or 16
			speedState.value = val
			if speedState.enabled and Humanoid then Humanoid.WalkSpeed = val end
		end,
	})

	playerTab:AddToggle("Fly", {
		Title = "Fly",
		Default = false,
		Callback = function(on)
			if on then
				if HRP then
					if not HRP:FindFirstChild("KP_FlyBV") then
						local bv = Instance.new("BodyVelocity")
						bv.MaxForce = Vector3.new(1e5,1e5,1e5)
						bv.Velocity = Vector3.new(0,0,0)
						bv.Name = "KP_FlyBV"
						bv.Parent = HRP
					end
					if not HRP:FindFirstChild("KP_FlyBG") then
						local bg = Instance.new("BodyGyro")
						bg.MaxTorque = Vector3.new(1e5,1e5,1e5)
						bg.P = 3000
						bg.Parent = HRP
					end
				end
			else
				if HRP then
					for _,c in ipairs(HRP:GetChildren()) do
						if c.Name == "KP_FlyBV" or c.Name == "KP_FlyBG" then pcall(function() c:Destroy() end) end
					end
				end
			end
		end,
	})

	playerTab:AddToggle("NoAnimations", {
		Title = "NoAnimations",
		Default = false,
		Callback = function(on) if on then enableNoAnimations() else disableNoAnimations() end end,
	})

	playerTab:AddToggle("Spin", {
		Title = "Spin",
		Default = false,
		Callback = function(on) spinState.enabled = on if on then startSpin() else stopSpin() end end,
	})
	playerTab:AddDropdown("SpinSpeed", {
		Title = "Spin Speed",
		Values = { "100", "200", "300", "400" },
		Default = 1,
		Callback = function(sel) spinState.speed = tonumber(sel) or 100 end,
	})

	playerTab:AddToggle("Zoom", {
		Title = "Zoom",
		Default = false,
		Callback = function(on) if on then enableZoom() else disableZoom() end end,
	})

	playerTab:AddToggle("Freecam", {
		Title = "Freecam",
		Default = false,
		Callback = function(on) if on then enableFreecam() else disableFreecam() end end,
	})

	playerTab:AddToggle("InfiniteJump", {
		Title = "InfiniteJump",
		Default = false,
		Callback = function(on) if on then enableInfiniteJump() else disableInfiniteJump() end end,
	})
end

-- Performance tab
do
	perfTab:AddToggle("AntiLag", {
		Title = "Anti-Lag",
		Default = false,
		Callback = function(on) antiLagState.enabled = on if not on then disableNoDetailed(); disableChunkRender() end end,
	})
	perfTab:AddDropdown("AntiLagMode", {
		Title = "Mode",
		Values = { "NoMesh", "ChunkRender", "Distant Horizons", "240 FPS Unlocker" },
		Default = 1,
		Callback = function(sel) applyAntiLagMode(sel) end,
	})

	perfTab:AddToggle("ChunkDistanceToggle", {
		Title = "Chunk Distance To Render",
		Default = false,
		Callback = function(on) if on then enableChunkRender(chunkState.gray) else disableChunkRender() end end,
	})
	perfTab:AddSlider("ChunkDistanceSlider", {
		Title = "Chunk Distance (grid)",
		Min = 1,
		Max = 32,
		Default = 8,
		Rounding = 0,
		Callback = function(val) setChunkDistance(val) end,
	})
end

-- VPN tab placeholder
do
	vpnTab:AddParagraph({
		Title = "VPN",
		Content = "Features coming soon..."
	})
end

-- Player join/leave handling
Players.PlayerAdded:Connect(function(p)
	p.CharacterAdded:Connect(function(c)
		if espState.enabled then updateESP() end
		if chamState.enabled and p ~= LocalPlayer then
			local h = Instance.new("Highlight")
			h.Name = "KP_Cham"
			h.Adornee = c
			h.FillColor = Color3.fromRGB(255,0,255)
			h.Parent = workspace
			chamState.highlights[p] = h
		end
		if noAnimState.enabled then stripAnimationsFromCharacter(c) end
	end)
end)
Players.PlayerRemoving:Connect(function(p)
	if espState.guis[p] then
		if espState.guis[p].gui and espState.guis[p].gui.Parent then espState.guis[p].gui:Destroy() end
		espState.guis[p] = nil
	end
	if chamState.highlights[p] then
		if chamState.highlights[p].Parent then chamState.highlights[p]:Destroy() end
		chamState.highlights[p] = nil
	end
end)

-- Cleanup on leave
LocalPlayer.AncestryChanged:Connect(function()
	if not LocalPlayer:IsDescendantOf(game) then
		disableChunkRender()
		disableNoDetailed()
		disableNo3DRender()
		disableFullbright()
		disableChams()
		disableNoAnimations()
		restoreSpeed()
		disableZoom()
		disableFreecam()
		disableInfiniteJump()
	end
end)

-- KP Client toggle button + store controller for future cleanup
do
	local protectgui = protectgui or (syn and syn.protect_gui) or function() end

	-- Create the toggle button ScreenGui
	local ToggleGui = Instance.new("ScreenGui")
	ToggleGui.Name = "KP_ToggleGui"
	local successParent = RunService:IsStudio() and LocalPlayer.PlayerGui or game:GetService("CoreGui")
	ToggleGui.Parent = successParent
	protectgui(ToggleGui)

	local ToggleButton = Instance.new("TextButton")
	ToggleButton.Name = "KP_ToggleButton"
	ToggleButton.Size = UDim2.new(0, 160, 0, 28)
	ToggleButton.Position = UDim2.new(0, 6, 0, 6)
	ToggleButton.AnchorPoint = Vector2.new(0, 0)
	ToggleButton.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	ToggleButton.BackgroundTransparency = 0
	ToggleButton.BorderSizePixel = 0
	ToggleButton.Text = "KP Client: Toggle UI"
	ToggleButton.TextColor3 = Color3.fromRGB(255, 0, 0)
	ToggleButton.Font = Enum.Font.SourceSansBold
	ToggleButton.TextSize = 16
	ToggleButton.Parent = ToggleGui

	local Tooltip = Instance.new("TextLabel")
	Tooltip.Size = UDim2.new(0, 160, 0, 20)
	Tooltip.Position = UDim2.new(0, 6, 0, 36)
	Tooltip.BackgroundTransparency = 1
	Tooltip.Text = "Left-click: Open/Close UI"
	Tooltip.TextColor3 = Color3.fromRGB(255, 0, 0)
	Tooltip.Font = Enum.Font.SourceSans
	Tooltip.TextSize = 12
	Tooltip.Visible = false
	Tooltip.Parent = ToggleGui

	-- store controller for cleanup on next run
	if getgenv then
		getgenv().KPClientController = {
			ToggleGui = ToggleGui,
			WindowRef = window,
		}
	end

	-- Toggle behavior
	local function toggleFluentWindow()
		local win = window or (Library and Library.Window)
		if not win or not win.Root then
			-- nothing to toggle (window may have been destroyed)
			return
		end
		win.Root.Visible = not win.Root.Visible
	end

	ToggleButton.MouseButton1Click:Connect(toggleFluentWindow)
	ToggleButton.MouseEnter:Connect(function() Tooltip.Visible = true end)
	ToggleButton.MouseLeave:Connect(function() Tooltip.Visible = false end)
end

-- End of combined script
