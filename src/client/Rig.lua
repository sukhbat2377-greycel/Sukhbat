-- Puts the hands and feet of an R15 character on the holds with IKControl.
-- Runs only for the local player's character (other players see the
-- body position but not the limb placement).

local Rig = {}

local controls: { [string]: IKControl } = {}
local targets: { [string]: BasePart } = {}
local targetFolder: Folder? = nil

local LIMBS = {
	LeftHand = { EndEffector = "LeftHand", ChainRoot = "LeftUpperArm" },
	RightHand = { EndEffector = "RightHand", ChainRoot = "RightUpperArm" },
	LeftFoot = { EndEffector = "LeftFoot", ChainRoot = "LeftUpperLeg" },
	RightFoot = { EndEffector = "RightFoot", ChainRoot = "RightUpperLeg" },
}

function Rig.setup(char: Model)
	Rig.cleanup()
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return -- R6: no IK, the body still moves correctly
	end
	local folder = Instance.new("Folder")
	folder.Name = "ClimbIKTargets"
	folder.Parent = workspace.CurrentCamera
	targetFolder = folder
	for name, limb in LIMBS do
		local effector = char:FindFirstChild(limb.EndEffector)
		local root = char:FindFirstChild(limb.ChainRoot)
		if effector and root then
			local target = Instance.new("Part")
			target.Name = name .. "Target"
			target.Anchored = true
			target.CanCollide = false
			target.CanQuery = false
			target.CanTouch = false
			target.Transparency = 1
			target.Size = Vector3.new(0.2, 0.2, 0.2)
			target.Parent = folder
			targets[name] = target

			local ok, ik = pcall(function()
				local c = Instance.new("IKControl")
				c.Name = "Climb" .. name
				c.Type = Enum.IKControlType.Position
				c.EndEffector = effector :: BasePart
				c.ChainRoot = root :: BasePart
				c.Target = target
				c.Enabled = false
				c.SmoothTime = 0.04
				c.Parent = humanoid
				return c
			end)
			if ok then
				controls[name] = ik
			end
		end
	end
end

function Rig.setEnabled(on: boolean)
	for _, c in controls do
		c.Enabled = on
	end
end

function Rig.setTarget(limb: string, position: Vector3)
	local t = targets[limb]
	if t then
		t.CFrame = CFrame.new(position)
	end
end

function Rig.cleanup()
	for _, c in controls do
		c:Destroy()
	end
	controls = {}
	targets = {}
	if targetFolder then
		targetFolder:Destroy()
		targetFolder = nil
	end
end

return Rig
