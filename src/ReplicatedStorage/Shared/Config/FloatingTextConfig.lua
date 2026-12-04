--!strict

type FloatingTextDefinition = {
	Color: Color3,
	Prefix: string,
	Suffix: string,
	Scale: number,
	SpawnOffset: Vector3,
}

local FloatingTextConfig = {
	Types = {
		Damage = {
			Color = Color3.fromRGB(255, 50, 50),
			Prefix = "-",
			Suffix = "",
			Scale = 1.0,
			SpawnOffset = Vector3.new(0, 0, 0),
		},
		Heal = {
			Color = Color3.fromRGB(50, 255, 50),
			Prefix = "+",
			Suffix = "",
			Scale = 1.1,
			SpawnOffset = Vector3.new(0, 1.25, 0),
		},
		Absorbed = {
			Color = Color3.fromRGB(80, 210, 255),
			Prefix = "-",
			Suffix = " SHIELD",
			Scale = 0.95,
			SpawnOffset = Vector3.new(0, 1.75, 0),
		},
		Exp = {
			Color = Color3.fromRGB(0, 229, 255),
			Prefix = "+",
			Suffix = " EXP",
			Scale = 0.9,
			SpawnOffset = Vector3.new(0, 2.5, 0),
		},
	} :: { [string]: FloatingTextDefinition },
}

return FloatingTextConfig
