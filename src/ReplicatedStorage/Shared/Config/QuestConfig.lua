--!strict

local QuestConfig = {
	DailyQuestChain = {
		MaxDailySteps = 10,
		SkipCooldownSeconds = 90,
		FoodSelectionPercent = 80,
		ResetUtcOffsetHours = 7, -- Vietnam local midnight (UTC+7)
		-- Each Step requires multiple individually claimed assignments.
		-- Keep one active assignment at a time because QuestDaily has one description/Claim/Skip UI.
		-- Steps 1-6 require 2 tasks each; Steps 7-10 require 3 tasks each (24 tasks total).
		-- Every task claim pays the Reward configured for its current Step.
		Steps = {
			{
				QuestsPerStep = 2,
				Reward = { Diamonds = 50 },
				QuestPool = {
					{ Id = "DQ1_CommonFood_30", Type = "CollectFoodRarity", MetricKey = "Food_Common", Rarity = "Common", Target = 30, Weight = 1, Desc = "Thu thập 30 Common Food" },
					{ Id = "DQ1_CommonRed_20", Type = "CollectFoodType", MetricKey = "FoodType_CommonRed", FoodType = "CommonRed", Target = 20, Weight = 1, Desc = "Thu thập 20 CommonRed Food" },
					{ Id = "DQ1_CommonGreen_20", Type = "CollectFoodType", MetricKey = "FoodType_CommonGreen", FoodType = "CommonGreen", Target = 20, Weight = 1, Desc = "Thu thập 20 CommonGreen Food" },
					{ Id = "DQ1_CommonBlue_20", Type = "CollectFoodType", MetricKey = "FoodType_CommonBlue", FoodType = "CommonBlue", Target = 20, Weight = 1, Desc = "Thu thập 20 CommonBlue Food" },
					{ Id = "DQ1_Kill_1", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 1, Weight = 1, Desc = "Hạ gục 1 người chơi" },
					{ Id = "DQ1_Round_1", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 1, Weight = 1, Desc = "Hoàn thành 1 round" },
					{ Id = "DQ1_Damage_2000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 2000, Weight = 1, Desc = "Gây 2.000 sát thương HP lên người chơi" },
				},
			},
			{
				QuestsPerStep = 2,
				Reward = { Diamonds = 80 },
				QuestPool = {
					{ Id = "DQ2_CommonFood_60", Type = "CollectFoodRarity", MetricKey = "Food_Common", Rarity = "Common", Target = 60, Weight = 1, Desc = "Thu thập 60 Common Food" },
					{ Id = "DQ2_UncommonFood_12", Type = "CollectFoodRarity", MetricKey = "Food_Uncommon", Rarity = "Uncommon", Target = 12, Weight = 1, Desc = "Thu thập 12 Uncommon Food" },
					{ Id = "DQ2_CommonRed_30", Type = "CollectFoodType", MetricKey = "FoodType_CommonRed", FoodType = "CommonRed", Target = 30, Weight = 1, Desc = "Thu thập 30 CommonRed Food" },
					{ Id = "DQ2_UncommonIce_10", Type = "CollectFoodType", MetricKey = "FoodType_UncommonIce", FoodType = "UncommonIce", Target = 10, Weight = 1, Desc = "Thu thập 10 Uncommon Ice Food" },
					{ Id = "DQ2_Kill_1", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 1, Weight = 1, Desc = "Hạ gục 1 người chơi" },
					{ Id = "DQ2_Round_1", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 1, Weight = 1, Desc = "Hoàn thành 1 round" },
					{ Id = "DQ2_Damage_4000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 4000, Weight = 1, Desc = "Gây 4.000 sát thương HP lên người chơi" },
				},
			},
			{
				QuestsPerStep = 2,
				Reward = { Diamonds = 120 },
				QuestPool = {
					{ Id = "DQ3_UncommonFood_30", Type = "CollectFoodRarity", MetricKey = "Food_Uncommon", Rarity = "Uncommon", Target = 30, Weight = 1, Desc = "Thu thập 30 Uncommon Food" },
					{ Id = "DQ3_RareFood_10", Type = "CollectFoodRarity", MetricKey = "Food_Rare", Rarity = "Rare", Target = 10, Weight = 1, Desc = "Thu thập 10 Rare Food" },
					{ Id = "DQ3_UncommonIce_18", Type = "CollectFoodType", MetricKey = "FoodType_UncommonIce", FoodType = "UncommonIce", Target = 18, Weight = 1, Desc = "Thu thập 18 Uncommon Ice Food" },
					{ Id = "DQ3_RareAmber_7", Type = "CollectFoodType", MetricKey = "FoodType_RareAmber", FoodType = "RareAmber", Target = 7, Weight = 1, Desc = "Thu thập 7 Rare Amber Food" },
					{ Id = "DQ3_Kill_2", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 2, Weight = 1, Desc = "Hạ gục 2 người chơi" },
					{ Id = "DQ3_Round_2", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 2, Weight = 1, Desc = "Hoàn thành 2 round" },
					{ Id = "DQ3_Damage_7000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 7000, Weight = 1, Desc = "Gây 7.000 sát thương HP lên người chơi" },
				},
			},
			{
				QuestsPerStep = 2,
				Reward = { Diamonds = 180 },
				QuestPool = {
					{ Id = "DQ4_RareFood_25", Type = "CollectFoodRarity", MetricKey = "Food_Rare", Rarity = "Rare", Target = 25, Weight = 1, Desc = "Thu thập 25 Rare Food" },
					{ Id = "DQ4_EpicFood_8", Type = "CollectFoodRarity", MetricKey = "Food_Epic", Rarity = "Epic", Target = 8, Weight = 1, Desc = "Thu thập 8 Epic Food" },
					{ Id = "DQ4_RareAmber_12", Type = "CollectFoodType", MetricKey = "FoodType_RareAmber", FoodType = "RareAmber", Target = 12, Weight = 1, Desc = "Thu thập 12 Rare Amber Food" },
					{ Id = "DQ4_EpicViolet_4", Type = "CollectFoodType", MetricKey = "FoodType_EpicViolet", FoodType = "EpicViolet", Target = 4, Weight = 1, Desc = "Thu thập 4 Epic Violet Food" },
					{ Id = "DQ4_Kill_2", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 2, Weight = 1, Desc = "Hạ gục 2 người chơi" },
					{ Id = "DQ4_Round_2", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 2, Weight = 1, Desc = "Hoàn thành 2 round" },
					{ Id = "DQ4_Damage_10000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 10000, Weight = 1, Desc = "Gây 10.000 sát thương HP lên người chơi" },
				},
			},
			{
				QuestsPerStep = 2,
				Reward = { Diamonds = 250 },
				QuestPool = {
					{ Id = "DQ5_EpicFood_15", Type = "CollectFoodRarity", MetricKey = "Food_Epic", Rarity = "Epic", Target = 15, Weight = 1, Desc = "Thu thập 15 Epic Food" },
					{ Id = "DQ5_LegendaryFood_4", Type = "CollectFoodRarity", MetricKey = "Food_Legendary", Rarity = "Legendary", Target = 4, Weight = 1, Desc = "Thu thập 4 Legendary Food" },
					{ Id = "DQ5_EpicViolet_12", Type = "CollectFoodType", MetricKey = "FoodType_EpicViolet", FoodType = "EpicViolet", Target = 12, Weight = 1, Desc = "Thu thập 12 Epic Violet Food" },
					{ Id = "DQ5_LegendaryGold_2", Type = "CollectFoodType", MetricKey = "FoodType_LegendaryGold", FoodType = "LegendaryGold", Target = 2, Weight = 1, Desc = "Thu thập 2 Legendary Gold Food" },
					{ Id = "DQ5_Kill_3", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 3, Weight = 1, Desc = "Hạ gục 3 người chơi" },
					{ Id = "DQ5_Round_3", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 3, Weight = 1, Desc = "Hoàn thành 3 round" },
					{ Id = "DQ5_Damage_15000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 15000, Weight = 1, Desc = "Gây 15.000 sát thương HP lên người chơi" },
				},
			},
			{
				QuestsPerStep = 2,
				Reward = { Diamonds = 250 },
				QuestPool = {
					{ Id = "DQ6_EpicFood_22", Type = "CollectFoodRarity", MetricKey = "Food_Epic", Rarity = "Epic", Target = 22, Weight = 1, Desc = "Thu thập 22 Epic Food" },
					{ Id = "DQ6_LegendaryFood_6", Type = "CollectFoodRarity", MetricKey = "Food_Legendary", Rarity = "Legendary", Target = 6, Weight = 1, Desc = "Thu thập 6 Legendary Food" },
					{ Id = "DQ6_RareAmber_20", Type = "CollectFoodType", MetricKey = "FoodType_RareAmber", FoodType = "RareAmber", Target = 20, Weight = 1, Desc = "Thu thập 20 Rare Amber Food" },
					{ Id = "DQ6_LegendaryGold_4", Type = "CollectFoodType", MetricKey = "FoodType_LegendaryGold", FoodType = "LegendaryGold", Target = 4, Weight = 1, Desc = "Thu thập 4 Legendary Gold Food" },
					{ Id = "DQ6_Kill_3", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 3, Weight = 1, Desc = "Hạ gục 3 người chơi" },
					{ Id = "DQ6_Round_3", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 3, Weight = 1, Desc = "Hoàn thành 3 round" },
					{ Id = "DQ6_Damage_20000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 20000, Weight = 1, Desc = "Gây 20.000 sát thương HP lên người chơi" },
				},
			},
			{
				QuestsPerStep = 3,
				Reward = { Diamonds = 250 },
				QuestPool = {
					{ Id = "DQ7_EpicFood_30", Type = "CollectFoodRarity", MetricKey = "Food_Epic", Rarity = "Epic", Target = 30, Weight = 1, Desc = "Thu thập 30 Epic Food" },
					{ Id = "DQ7_LegendaryFood_8", Type = "CollectFoodRarity", MetricKey = "Food_Legendary", Rarity = "Legendary", Target = 8, Weight = 1, Desc = "Thu thập 8 Legendary Food" },
					{ Id = "DQ7_RareAmber_25", Type = "CollectFoodType", MetricKey = "FoodType_RareAmber", FoodType = "RareAmber", Target = 25, Weight = 1, Desc = "Thu thập 25 Rare Amber Food" },
					{ Id = "DQ7_EpicViolet_20", Type = "CollectFoodType", MetricKey = "FoodType_EpicViolet", FoodType = "EpicViolet", Target = 20, Weight = 1, Desc = "Thu thập 20 Epic Violet Food" },
					{ Id = "DQ7_Kill_4", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 4, Weight = 1, Desc = "Hạ gục 4 người chơi" },
					{ Id = "DQ7_Round_4", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 4, Weight = 1, Desc = "Hoàn thành 4 round" },
					{ Id = "DQ7_Damage_25000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 25000, Weight = 1, Desc = "Gây 25.000 sát thương HP lên người chơi" },
				},
			},
			{
				QuestsPerStep = 3,
				Reward = { Diamonds = 250 },
				QuestPool = {
					{ Id = "DQ8_EpicFood_30", Type = "CollectFoodRarity", MetricKey = "Food_Epic", Rarity = "Epic", Target = 30, Weight = 1, Desc = "Thu thập 30 Epic Food" },
					{ Id = "DQ8_LegendaryFood_10", Type = "CollectFoodRarity", MetricKey = "Food_Legendary", Rarity = "Legendary", Target = 10, Weight = 1, Desc = "Thu thập 10 Legendary Food" },
					{ Id = "DQ8_EpicViolet_24", Type = "CollectFoodType", MetricKey = "FoodType_EpicViolet", FoodType = "EpicViolet", Target = 24, Weight = 1, Desc = "Thu thập 24 Epic Violet Food" },
					{ Id = "DQ8_LegendaryGold_8", Type = "CollectFoodType", MetricKey = "FoodType_LegendaryGold", FoodType = "LegendaryGold", Target = 8, Weight = 1, Desc = "Thu thập 8 Legendary Gold Food" },
					{ Id = "DQ8_Kill_4", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 4, Weight = 1, Desc = "Hạ gục 4 người chơi" },
					{ Id = "DQ8_Round_4", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 4, Weight = 1, Desc = "Hoàn thành 4 round" },
					{ Id = "DQ8_Damage_35000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 35000, Weight = 1, Desc = "Gây 35.000 sát thương HP lên người chơi" },
				},
			},
			{
				QuestsPerStep = 3,
				Reward = { Diamonds = 250 },
				QuestPool = {
					{ Id = "DQ9_EpicFood_40", Type = "CollectFoodRarity", MetricKey = "Food_Epic", Rarity = "Epic", Target = 40, Weight = 1, Desc = "Thu thập 40 Epic Food" },
					{ Id = "DQ9_LegendaryFood_12", Type = "CollectFoodRarity", MetricKey = "Food_Legendary", Rarity = "Legendary", Target = 12, Weight = 1, Desc = "Thu thập 12 Legendary Food" },
					{ Id = "DQ9_EpicViolet_30", Type = "CollectFoodType", MetricKey = "FoodType_EpicViolet", FoodType = "EpicViolet", Target = 30, Weight = 1, Desc = "Thu thập 30 Epic Violet Food" },
					{ Id = "DQ9_LegendaryGold_10", Type = "CollectFoodType", MetricKey = "FoodType_LegendaryGold", FoodType = "LegendaryGold", Target = 10, Weight = 1, Desc = "Thu thập 10 Legendary Gold Food" },
					{ Id = "DQ9_Kill_5", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 5, Weight = 1, Desc = "Hạ gục 5 người chơi" },
					{ Id = "DQ9_Round_5", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 5, Weight = 1, Desc = "Hoàn thành 5 round" },
					{ Id = "DQ9_Damage_45000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 45000, Weight = 1, Desc = "Gây 45.000 sát thương HP lên người chơi" },
				},
			},
			{
				QuestsPerStep = 3,
				Reward = { Diamonds = 250 },
				QuestPool = {
					{ Id = "DQ10_EpicFood_50", Type = "CollectFoodRarity", MetricKey = "Food_Epic", Rarity = "Epic", Target = 50, Weight = 1, Desc = "Thu thập 50 Epic Food" },
					{ Id = "DQ10_LegendaryFood_15", Type = "CollectFoodRarity", MetricKey = "Food_Legendary", Rarity = "Legendary", Target = 15, Weight = 1, Desc = "Thu thập 15 Legendary Food" },
					{ Id = "DQ10_EpicViolet_40", Type = "CollectFoodType", MetricKey = "FoodType_EpicViolet", FoodType = "EpicViolet", Target = 40, Weight = 1, Desc = "Thu thập 40 Epic Violet Food" },
					{ Id = "DQ10_LegendaryGold_12", Type = "CollectFoodType", MetricKey = "FoodType_LegendaryGold", FoodType = "LegendaryGold", Target = 12, Weight = 1, Desc = "Thu thập 12 Legendary Gold Food" },
					{ Id = "DQ10_Kill_5", Type = "KillPlayers", MetricKey = "PlayerKills", Target = 5, Weight = 1, Desc = "Hạ gục 5 người chơi" },
					{ Id = "DQ10_Round_5", Type = "CompleteRounds", MetricKey = "CompletedRounds", Target = 5, Weight = 1, Desc = "Hoàn thành 5 round" },
					{ Id = "DQ10_Damage_60000", Type = "DealPlayerDamage", MetricKey = "PlayerDamageDealt", Target = 60000, Weight = 1, Desc = "Gây 60.000 sát thương HP lên người chơi" },
				},
			},
		},
	},
}

return QuestConfig
