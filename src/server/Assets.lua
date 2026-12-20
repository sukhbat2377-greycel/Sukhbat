-- Optional 3D models kept in ServerStorage.ClimbAssets (tent, stove, ice axe,
-- helmet, pack, rope, crampons, boulders). They were made with Roblox's 3D
-- generator in Studio. If the folder or a model is missing, the builder
-- falls back to simple parts, so the game still works from a fresh sync.

local ServerStorage = game:GetService("ServerStorage")

local Assets = {}

function Assets.has(name: string): boolean
	local lib = ServerStorage:FindFirstChild("ClimbAssets")
	local a = lib and lib:FindFirstChild(name)
	return a ~= nil and a:IsA("Model")
end

-- A copy of the model scaled so its longest side equals the longest side of
-- `size`, with its bounding box centred on `cf` (or resting on the bottom of
-- the box when `ground` is true).
function Assets.fit(name: string, cf: CFrame, size: Vector3, ground: boolean?): Model?
	if not Assets.has(name) then
		return nil
	end
	local m = ((ServerStorage :: any).ClimbAssets[name] :: Model):Clone()
	local _, bb = m:GetBoundingBox()
	local longest = math.max(bb.X, bb.Y, bb.Z)
	if longest > 0 then
		m:ScaleTo(m:GetScale() * math.max(size.X, size.Y, size.Z) / longest)
	end
	local bbcf, bbs = m:GetBoundingBox()
	local target = cf
	if ground then
		target = cf * CFrame.new(0, -size.Y / 2 + bbs.Y / 2, 0)
	end
	local rel = m:GetPivot():ToObjectSpace(bbcf)
	m:PivotTo(target * rel:Inverse())
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		end
	end
	return m
end

-- Fits a model to a part and welds it on, for gear worn on the body.
function Assets.wear(name: string, host: BasePart): Model?
	local m = Assets.fit(name, host.CFrame, host.Size, false)
	if not m then
		return nil
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.Massless = true
			local w = Instance.new("WeldConstraint")
			w.Part0 = host
			w.Part1 = d
			w.Parent = d
		end
	end
	return m
end

return Assets
