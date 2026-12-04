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
local DEFAULT_YAW_DAMPING = 40
local DEFAULT_FORWARD_DRAG = 1
local DEFAULT_SIDE_DRAG = 3

const DRAG_ENABLED = true
const AIR_DRAG = 1.5

const TRY_TEST_VEHICLES = true
const TEST_HOVERCRAFT_TAG = "TestHovercraft"
const TEST_FORWARD_SPEED = 0--20
const TEST_TURN_SPEED = 0--20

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
		YawDamping: number,
		ForwardDrag: number,
		SideDrag: number,
		
		Root: BasePart,
		Seat: VehicleSeat,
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

			local LinearVelocity = Data.Root.AssemblyLinearVelocity
			local AngularVelocity = Data.Root.AssemblyAngularVelocity

			local TurnTorque = TotalMass * Data.TurnSpeed
			local YawDamping = TotalMass * Data.YawDamping

			local ForwardDirection = Vector3.new(Data.Root.CFrame.LookVector.X, 0, Data.Root.CFrame.LookVector.Z).Unit
			local RightDirection = Vector3.new(Data.Root.CFrame.RightVector.X, 0, Data.Root.CFrame.RightVector.Z).Unit
			
			local ForwardSpeed = LinearVelocity:Dot(ForwardDirection)
			local SideSpeed = LinearVelocity:Dot(RightDirection)

			local ForwardThrust = TotalMass * Data.ForwardSpeed
			local ForwardDrag = 0
			local SideDrag = 0
			
			if DRAG_ENABLED then
				SideDrag = -SideSpeed * TotalMass * Data.SideDrag
				ForwardDrag = ForwardSpeed * TotalMass * Data.ForwardDrag
			end

			if Data.Seat.Occupant then
				Data.ForwardSpeed = Data.Seat.ThrottleFloat * 100
				Data.TurnSpeed = Data.Seat.SteerFloat * 50
			else
				Data.ForwardSpeed = 0
				Data.TurnSpeed = 0
			end

			Data.TurningTorque.Torque = Vector3.new(0, -TurnTorque - (AngularVelocity.Y * YawDamping), 0)
			Data.ForwardForce.Force = Vector3.new(SideDrag, 0, -ForwardThrust + ForwardDrag)
		end
	end)
end

function HovercraftService.AddVehicle(Vehicle: Model)
	local Root = Vehicle:FindFirstChild("Root") :: BasePart?
	local Seat = Vehicle:FindFirstChild("VehicleSeat") :: VehicleSeat?
	if not Root or not Seat then warn("Vehicle is missing Root or VehicleSeat!"); return end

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

	Seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		task.defer(function()
			if not Root then return end
			if not Root.Parent then return end
			Root:SetNetworkOwner(nil)
		end)
	end)

	AllHovercrafts[Vehicle] = {
		Active = true,

		HoverHeight = Vehicle:GetAttribute("HoverHeight") or DEFAULT_HOVER_HEIGHT,
		BounceSpeed = Vehicle:GetAttribute("BounceSpeed") or DEFAULT_BOUNCE_SPEED,
		DampingRatio = Vehicle:GetAttribute("DampingRation") or DEFAULT_DAMPING_RATIO,
		YawDamping = Vehicle:GetAttribute("YawDamping") or DEFAULT_YAW_DAMPING,
		ForwardDrag = Vehicle:GetAttribute("ForwardDrag") or DEFAULT_FORWARD_DRAG,
		SideDrag = Vehicle:GetAttribute("SideDrag") or DEFAULT_SIDE_DRAG,
		
		Root = Root,
		Seat = Seat,
		ThrustPoints = ThrustPoints,
		ThrustForces = ThrustForces,
		NumThrusters = #ThrustPoints,
		
		DragForce = DragForce,
		ForwardForce = ForwardForce,
		TurningTorque = TurningTorque,

		ForwardSpeed = if IsTestVehicle then TEST_FORWARD_SPEED else 0,
		TurnSpeed = if IsTestVehicle then TEST_TURN_SPEED else 0,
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