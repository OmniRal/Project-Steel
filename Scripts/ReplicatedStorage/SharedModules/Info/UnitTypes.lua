-- OmniRal

local UnitTypes = {}

-- Health, which has health gain over time
export type Attribute = {
	Base: number,
	Min: number?,
	Max: number?,
}

-- States
-- Stun
export type State = {
	Active: boolean,
	Priority: number,
	ActiveByDefault: boolean? -- When true, this state will naturally be true
}

export type UnitValues = {
	Attributes: {
		[string]: Attribute,
	},
	States: {
		[string]: State,
	}
}

return UnitTypes