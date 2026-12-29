--!strict

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

-- BillboardGui.MaxDistance is configured in Studio. This controller only
-- controls HP visibility and keeps the displayed health ratio synchronized.
local function updateUiForFood(foodModel: Model)
	local ui = foodModel:FindFirstChild("FoodWorldUI")
	if not (ui and ui:IsA("BillboardGui")) then
		return
	end

	local maxHp = foodModel:GetAttribute("FoodMaxHP")
	local hp = foodModel:GetAttribute("FoodHP")
	local hasHp = typeof(maxHp) == "number"
		and maxHp > 0
		and typeof(hp) == "number"
	ui.Enabled = hasHp and (hp :: number) > 0

	local fill = ui:FindFirstChild("HpBarBackground")
	fill = fill and fill:FindFirstChild("HpBarFill")
	if fill and fill:IsA("Frame") and hasHp then
		local ratio = math.clamp((hp :: number) / (maxHp :: number), 0, 1)
		fill.Size = UDim2.fromScale(ratio, 1)
	end
end

RunService.RenderStepped:Connect(function()
	local maps = Workspace:FindFirstChild("Maps")
	if not (maps and maps:IsA("Folder")) then
		return
	end

	for _, map in ipairs(maps:GetChildren()) do
		local foodContainer = map:FindFirstChild("FoodContainer")
		if foodContainer and foodContainer:IsA("Folder") then
			for _, food in ipairs(foodContainer:GetChildren()) do
				if food:IsA("Model") then
					updateUiForFood(food)
				end
			end
		end
	end
end)
