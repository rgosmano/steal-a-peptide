--!strict
-- KitRig: puts together a character made of rigid single-colour pieces from an art kit and
-- poses it every frame. Kit pieces are named <Bone>_<Colour>; "Pivot_<Bone>" parts mark the
-- joints and "Pivot_Origin" the point between the feet (see tools/blender/kitlib.py).
-- A pose is a joint rotation per bone; each bone turns about its pivot, inside its parent.
-- Used by MerchantController (the Bead Bandit predates it and has its own copy of this logic).
local Workspace = game:GetService("Workspace")

local KitRig = {}

export type Pose = { [string]: CFrame }

export type Rig = {
	model: Model,
	parts: { BasePart },
	rest: { CFrame },
	bones: { string },
	colours: { string },
	pivots: { [string]: Vector3 },
	order: { string },
	parent: { [string]: string },
	pose: Pose,
	hips: Vector3,
}

-- `order` lists bones parents-first; `parent` maps a bone to its parent bone (roots omitted).
function KitRig.build(kit: Model, colors: { [string]: Color3 }, order: { string }, parent: { [string]: string }, materialFor: ((string) -> Enum.Material)?): Rig
	local origin = (kit:FindFirstChild("Pivot_Origin") :: BasePart).Position
	local base = CFrame.new(origin)
	local model = Instance.new("Model")
	model.Name = kit.Name .. "Look"
	local rig: Rig = {
		model = model,
		parts = {},
		rest = {},
		bones = {},
		colours = {},
		pivots = {},
		order = order,
		parent = parent,
		pose = {},
		hips = Vector3.zero,
	}
	for _, t in kit:GetChildren() do
		if not t:IsA("BasePart") then
			continue
		end
		local bone, colour = string.match(t.Name, "^(%w+)_(%w+)$")
		if not bone or not colour then
			continue
		end
		if bone == "Pivot" then
			rig.pivots[colour] = t.Position - origin
			continue
		end
		local p = t:Clone()
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = colour ~= "Gold" and colour ~= "Gem"
		p.Color = colors[colour] or p.Color
		p.Material = if materialFor then materialFor(colour) else Enum.Material.SmoothPlastic
		p.Reflectance = if colour == "Gold" then 0.15 elseif colour == "Gem" then 0.2 else 0
		p.Parent = model
		table.insert(rig.parts, p)
		table.insert(rig.rest, base:ToObjectSpace(t.CFrame))
		table.insert(rig.bones, bone)
		table.insert(rig.colours, colour)
	end
	for _, b in order do
		rig.pose[b] = CFrame.identity
		rig.pivots[b] = rig.pivots[b] or Vector3.zero
	end
	return rig
end

-- Eases the current pose toward `target` (bones missing from target ease back to rest).
function KitRig.smooth(rig: Rig, target: Pose, hips: Vector3, dt: number, rate: number)
	local a = 1 - math.exp(-dt * rate)
	for _, b in rig.order do
		rig.pose[b] = rig.pose[b]:Lerp(target[b] or CFrame.identity, a)
	end
	rig.hips = rig.hips:Lerp(hips, a)
end

-- Places every piece. `origin` is the world CFrame of the point between her feet.
function KitRig.apply(rig: Rig, origin: CFrame)
	local M: { [string]: CFrame } = {}
	for _, b in rig.order do
		local piv = rig.pivots[b]
		local j = CFrame.new(piv) * rig.pose[b] * CFrame.new(-piv)
		local p = rig.parent[b]
		M[b] = if p then M[p] * j else CFrame.new(rig.hips) * j
	end
	local cfs = table.create(#rig.parts)
	for i, _ in rig.parts do
		cfs[i] = origin * M[rig.bones[i]] * rig.rest[i]
	end
	Workspace:BulkMoveTo(rig.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Shows or hides every piece of one colour (eyes open / shut).
function KitRig.setVisible(rig: Rig, colour: string, visible: boolean)
	for i, p in rig.parts do
		if rig.colours[i] == colour then
			p.Transparency = if visible then 0 else 1
		end
	end
end

return KitRig
