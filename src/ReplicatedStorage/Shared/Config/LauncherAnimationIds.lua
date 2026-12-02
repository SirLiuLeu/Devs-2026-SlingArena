--!strict

-- Fill each Launcher rig's animation asset IDs in Studio.
-- Values may be either "rbxassetid://123" or "123".
-- Keep an empty string until the matching rig animation has been uploaded.

local LauncherAnimationIds: { [string]: { [string]: string } } = {
	Normalduck = {
		Idle = "86075839703899",
		Move = "90230156517064",
		Launch = "93946043484680",
		Knockback = "135293715938848",
	},
	Kingduck = {
		Idle = "86075839703899",
		Move = "90230156517064",
		Launch = "93946043484680",
		Knockback = "135293715938848",
	},
	Witchduck = {
		Idle = "86075839703899",
		Move = "90230156517064",
		Launch = "93946043484680",
		Knockback = "135293715938848",
	},
	Drakeduck = {
		Idle = "86075839703899",
		Move = "90230156517064",
		Launch = "93946043484680",
		Knockback = "135293715938848",
	},
	Shielduck = {
		Idle = "86075839703899",
		Move = "90230156517064",
		Launch = "93946043484680",
		Knockback = "135293715938848",
	},
}

return LauncherAnimationIds
