-- OmniRal

local UnitManagerService = {}

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Services
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

const Workspace = game:GetService("Workspace")

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Constants
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

const ENABLED = true -- Set it to FALSE for games that do NOT need this service

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Types
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

type Unit = Player | Model

-- Attributes
-- Health, which has health gain over time
--

-- States
-- Stun

type Attribute = {
	Base: number,
	Min: number?,
	Max: number?,
}

type State = {
	Active: boolean,
	Priority: number,
	ActiveByDefault: boolean? -- When true, this state will naturally be true
}

type UnitValues = {
	Attributes: {
		[string]: Attribute,
	},
	States: {
		[string]: State,
	}
}

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Modules
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Remotes
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Variables
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

local BaseValues: UnitValues = {
	Attributes = {
		Health = {Base = 100, Min = 0, Max = math.huge},
		Health_Gain = {Base = 1, Min = -math.huge, Max = math.huge},
		Mana = {Base = 50, Min = 0, Max = math.huge},
		Main_Gain = {Base = 1, Min = -math.huge, Max = math.huge},

		WalkSpeed = {Base = 16, Min = 1, Max = 50},
		JumpHeight = {Base = 7, Min = 5, Max = 15},
	},

	States = {
		Stunned = {Active = false, Priority = 100}
	}
}

local AllUnits: {
	[Unit]: {
		Values: {},
		History: {},

		Root: BasePart?,
		Human: Humanoid?,
		UnitModel: Model?, -- If the unit has a different model; really just for players
	}
} = {}
local UnitsFolder: Folder? = nil

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Private Functions
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

local function CharacterAdded(Character: Model)
	if Character:GetAttribute("UnitManagerSetupComplete") then return end
	Character:SetAttribute("UnitManagerSetupComplete", true)
end

local function PlayerAdded(Player: Player)
	Player.CharacterAdded:Connect(CharacterAdded)
end

local function PlayerRemoving(Player: Player)
	
end

------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

function UnitManagerService.AddUnit(Unit: Player | Model, Reset: boolean)
	if not ENABLED then return end

	local UnitModel = Unit
	if Unit:IsA("Player") and Unit.Character then
		UnitModel = Unit.Character
	end
	
	local Root = UnitModel:FindFirstChild("HumanoidRootPart") :: BasePart?
	local Human: Humanoid? = UnitModel:FindFirstChild("Humanoid")

	local UData = AllUnits[Unit]
	if not UData or Reset then
		AllUnits[Unit] = {
			Values = {},
			History = {},
			Root = Root,
			Human = Human,
			UnitModel = UnitModel
		}
	
	else
		AllUnits[Unit].Root = Root
		AllUnits[Unit].Human = Human
		AllUnits[Unit].UnitModel = UnitModel
	end
end

function UnitManagerService.PlayerAdded(Player: Player)
	if not ENABLED then return end

	PlayerAdded(Player)
end

function UnitManagerService.PlayerRemoving(Player: Player)
	if not ENABLED then return end

	PlayerRemoving(Player)
end

function UnitManagerService:Init()
	if not ENABLED then return end

	local NewUnitsFolder = Instance.new("Folder")
	NewUnitsFolder.Name = "Units"
	NewUnitsFolder.Parent = Workspace
	UnitsFolder = NewUnitsFolder
end

return UnitManagerService

