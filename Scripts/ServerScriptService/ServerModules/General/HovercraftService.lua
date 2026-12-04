-- OmniRal

local HovercraftService = {}

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Services
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

const CollectionService = game:GetService("CollectionService")
const RunService = game:GetService("RunService")
const Workspace = game:GetService("Workspace")

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Constants
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

const GRAVITY = Workspace.Gravity

const DEFAULT_HOVER_HEIGHT = 5

const DEFAULT_BOUNCE_SPEED = 8
const DEFAULT_DAMPING_RATIO = 0.3

const DRAG_ENABLED = false
const AIR_DRAG = 1.5

const TRY_TEST_VEHICLES = true
const TEST_HOVERCRAFT_TAG = "TestHovercraft"
const TEST_FORWARD_SPEED = 500--4000
const TEST_TURN_SPEED = 500

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Types
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Modules
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Remotes
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Variables
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

local AllHovercrafts: {
	[Model]: {
		Active: boolean,

		HoverHeight: number,
		BounceSpeed: number,
		DampingRatio: number,
		
		Root: BasePart,
		NumThrusters: number,
		ThrustPoints: {Attachment},
		ThrustForces: {VectorForce},

		DragForce: VectorForce,
		ForwardForce: VectorForce,
		TurningTorque: Torque,

		ForwardSpeed: number,
		TurnSpeed: number,
	}
} = {}

local PreSimulationConnection: RBXScriptConnection? = nil

local VehiclesFolder: Folder? = nil

local ParamsExcludeList: {any} = {}
local RayParams = RaycastParams.new()
RayParams.FilterType = Enum.RaycastFilterType.Exclude
RayParams.ExcludeInstances = ParamsExcludeList
RayParams.IgnoreWater = true

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Private Functions
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

local function AddTestVehicles()
	if not TRY_TEST_VEHICLES then return end

	for _, Vehicle in CollectionService:GetTagged(TEST_HOVERCRAFT_TAG) do
		if not Vehicle:IsA("Model") then continue end
		HovercraftService.AddVehicle(Vehicle)
	end
end

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

function HovercraftService.Stop()
	if PreSimulationConnection then
		PreSimulationConnection:Disconnect()
		PreSimulationConnection = nil
	end
end

function HovercraftService.Run()
	HovercraftService.Stop()

	PreSimulationConnection = RunService.PreSimulation:Connect(function()
		for Vehicle, Data in AllHovercrafts do
			if not Data.Active then continue end

			local TotalMass = Data.Root.AssemblyMass
			local ThrusterMass = TotalMass / Data.NumThrusters

			local Stiffness = ThrusterMass * (Data.BounceSpeed ^ 2)
			local Damping = 2 * Data.DampingRatio * Data.BounceSpeed * ThrusterMass
			local MaxForce = ThrusterMass * GRAVITY * 5

			local YDirection = Data.Root.CFrame.UpVector

			for n, Point in ipairs(Data.ThrustPoints) do
				local Force = Data.ThrustForces[n]
				
				local Origin = Point.WorldPosition
				local RayDown = Workspace:Raycast(Origin, YDirection * -Data.HoverHeight, RayParams)
				if RayDown then
					local Compression = Data.HoverHeight - RayDown.Distance
					
					local PointVelocity = Data.Root:GetVelocityAtPosition(Origin)
					local DownVelocity = PointVelocity:Dot(YDirection)
					
					local DownwardForce = math.clamp((Compression * Stiffness) - (DownVelocity * Damping), 0, MaxForce)
					Force.Force = Vector3.new(0, DownwardForce, 0)

				else
					Force.Force = Vector3.zero
				end
			end
			
			Data.TurningTorque.Torque = Vector3.new(0, Data.TurnSpeed, 0)
			Data.ForwardForce.Force = Data.Root.CFrame.LookVector * Data.ForwardSpeed

			if DRAG_ENABLED then
				local Velocity = Data.Root.AssemblyLinearVelocity
				local FlatVelocity = Vector3.new(Velocity.X, 0, Velocity.Z)
				Data.DragForce.Force = -FlatVelocity * TotalMass * AIR_DRAG
			end
		end
	end)
end

function HovercraftService.AddVehicle(Vehicle: Model)
	local Root = Vehicle:FindFirstChild("Root") :: BasePart?
	if not Root then warn("Vehicle is missing Root!"); return end

	Root:SetNetworkOwner(nil)

	local IsTestVehicle = Vehicle:HasTag(TEST_HOVERCRAFT_TAG)

	local ThrustPoints: {Attachment} = {}
	local ThrustForces: {VectorForce} = {}

	-- Find thrusters and add vector forces into them
	for _, Thruster in Vehicle:GetChildren() do
		if not Thruster:IsA("BasePart") then continue end
		if Thruster.Name ~= "Thruster" then continue end
		
		local NewAttachment = Instance.new("Attachment")
		NewAttachment.Name = "ThrustPoint"
		NewAttachment.Parent = Thruster

		local NewVectorForce = Instance.new("VectorForce")
		NewVectorForce.Name = "ThrustForce"
		NewVectorForce.Attachment0 = NewAttachment
		NewVectorForce.Force = Vector3.new(0, 0, 0)
		NewVectorForce.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
		NewVectorForce.ApplyAtCenterOfMass = false
		NewVectorForce.Parent = Thruster

		table.insert(ThrustPoints, NewAttachment)
		table.insert(ThrustForces, NewVectorForce)
	end

	local CenterAttachment = Instance.new("Attachment")
	CenterAttachment.Name = "CenterPoint"
	CenterAttachment.Parent = Root

	local DragForce = Instance.new("VectorForce")
	DragForce.Name = "DragForce"
	DragForce.Attachment0 = CenterAttachment
	DragForce.Force = Vector3.zero
	DragForce.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
	DragForce.Parent = Root

	local ForwardForce = Instance.new("VectorForce")
	ForwardForce.Name = "ForwardForce"
	ForwardForce.Attachment0 = CenterAttachment
	ForwardForce.Force = Vector3.zero
	ForwardForce.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
	ForwardForce.Parent = Root

	local TurningTorque = Instance.new("Torque")
	TurningTorque.Name = "TurningTorque"
	TurningTorque.Attachment0 = CenterAttachment
	TurningTorque.Torque = if IsTestVehicle then Vector3.new(0, TEST_TURN_SPEED, 0) else Vector3.zero
	TurningTorque.Parent = Root

	AllHovercrafts[Vehicle] = {
		Active = true,

		HoverHeight = Vehicle:GetAttribute("HoverHeight") or DEFAULT_HOVER_HEIGHT,
		BounceSpeed = Vehicle:GetAttribute("BounceSpeed") or DEFAULT_BOUNCE_SPEED,
		DampingRatio = Vehicle:GetAttribute("DampingRation") or DEFAULT_DAMPING_RATIO,
		
		Root = Root,
		ThrustPoints = ThrustPoints,
		ThrustForces = ThrustForces,
		NumThrusters = #ThrustPoints,
		
		DragForce = DragForce,
		ForwardForce = ForwardForce,
		TurningTorque = TurningTorque,

		ForwardSpeed = if IsTestVehicle then TEST_FORWARD_SPEED else 0,
		TurnSpeed = if IsTestVehicle then TEST_TURN_SPEED else 0
	}
end

function HovercraftService.AddIgnoreObjectForRayParams(Object: any)
	table.insert(ParamsExcludeList, Object)
	RayParams.ExcludeInstances = ParamsExcludeList
end

function HovercraftService:Init()
	local NewFolder = Instance.new("Folder")
	NewFolder.Name = "HovercraftVehicles"
	NewFolder.Parent = Workspace
	VehiclesFolder = NewFolder

	HovercraftService.AddIgnoreObjectForRayParams(VehiclesFolder)
end

function HovercraftService:Deferred()
	AddTestVehicles()

	HovercraftService.Run()
end

return HovercraftService