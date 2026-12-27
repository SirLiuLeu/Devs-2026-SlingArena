--!strict

-- Player-facing ability descriptions for PetInventoryUI. Keep this separate from
-- PetAbilityProgressionConfig: this module describes behavior; progression config
-- remains the source of level-scaled numeric parameters.
local PetAbilityDisplayConfig = {}

PetAbilityDisplayConfig.Descriptions = {
	Titan = {
		vi = "Titan: tăng trọng lượng Launcher lên {weight}, tăng hình học chung của visual và hitbox lên {geometry}, knockback gây ra {outgoingKnockbackBonus} và giảm knockback nhận vào {incomingKnockbackReduction}. Hệ số hình học tăng tuyến tính theo Player Level hiện tại, từ 1x ở Level 1 đến 2x ở Level 100.",
		en = "Titan: increases Launcher weight to {weight}, scales visual and hitbox geometry together to {geometry}, increases outgoing knockback by {outgoingKnockbackBonus}, and reduces incoming knockback by {incomingKnockbackReduction}. Its geometry factor scales linearly with the current Player Level, from 1x at Level 1 to 2x at Level 100.",
	},
	LastStand = {
		vi = "Last Stand: tăng tối đa {lastStandDamageBonus} sát thương khi HP giảm xuống 20% hoặc thấp hơn. Hiệu ứng bắt đầu tăng khi HP dưới 80%.",
		en = "Last Stand: grants up to {lastStandDamageBonus} bonus damage at 20% HP or lower. The bonus ramps up below 80% HP.",
	},
	LauncherBoost = {
		vi = "Tăng {launcherStatBonus} các chỉ số cốt lõi của Launcher, không nhân chỉ số cơ bản từ Pet.",
		en = "Increases core Launcher stats by {launcherStatBonus}; Pet base stats are not included in this multiplier.",
	},
	Poison = {
		vi = "Va chạm áp dụng Poison: gây {damagePerTick} sát thương mỗi 0,5 giây trong 5 lần, bắt đầu sau 0,5 giây. Không cộng dồn trên cùng một Pet; mỗi Pet có chuỗi sát thương riêng.",
		en = "Collisions apply Poison: {damagePerTick} damage every 0.5 seconds for 5 ticks, starting after 0.5 seconds. Each equipped Pet runs its own sequence.",
	},
	PetBaseBoost = {
		vi = "Nhân {petBaseStatsMultiplier} phần HP và sát thương cơ bản đến từ rarity và level của toàn bộ Pet đang trang bị.",
		en = "Multiplies the rarity-and-level base HP and damage from all equipped Pets by {petBaseStatsMultiplier}.",
	},
	PlasmaBall = {
		vi = "Phoenix tự động bắn PlasmaBall mỗi 3 giây, gây 1.500 sát thương cơ bản mỗi phát. Mỗi Pet có vòng đời projectile riêng.",
		en = "Phoenix automatically fires a PlasmaBall every 3 seconds for 1,500 base damage per hit. Each equipped Pet owns an independent projectile lifecycle.",
	},
	Lifesteal = {
		vi = "Lifesteal: hồi {playerLifestealPercent} sát thương thực tế gây lên người chơi và {foodLifestealPercent} sát thương gây lên thức ăn; đồng thời tăng {baseDamage} sát thương cơ bản.",
		en = "Lifesteal: restores {playerLifestealPercent} of actual damage dealt to players and {foodLifestealPercent} of damage dealt to Food; also adds {baseDamage} base damage.",
	},
	MaxHPBoost = {
		vi = "Tăng {maxHPBonusPercent} HP tối đa sau khi cộng chỉ số Launcher và Pet.",
		en = "Increases final maximum HP by {maxHPBonusPercent} after Launcher and Pet base stats are combined.",
	},
	DamageBoost = {
		vi = "Tăng {damageBonusPercent} sát thương cơ bản sau khi cộng chỉ số Launcher và Pet.",
		en = "Increases final base damage by {damageBonusPercent} after Launcher and Pet base stats are combined.",
	},
	IronBody = {
		vi = "Giảm {damageReduction} sát thương nhận vào.",
		en = "Reduces incoming damage by {damageReduction}.",
	},
	AbsorbShield = {
		vi = "Tạo khiên hấp thụ tối đa {absorbCapacity} sát thương mỗi {refreshInterval}s. Khiên không chặn sát thương LavaTrap hoặc sát thương vòng bo (SafeZone).",
		en = "Creates a shield that absorbs up to {absorbCapacity} damage every {refreshInterval}s. LavaTrap and SafeZone ring damage bypass the shield.",
	},
	ExpBonus = {
		vi = "Tăng {expBonus} EXP nhận được.",
		en = "Increases EXP gained by {expBonus}.",
	},
	MoveSpeedBoost = {
		vi = "Tăng {moveSpeedBonusPercent} tốc độ di chuyển.",
		en = "Increases movement speed by {moveSpeedBonusPercent}.",
	},
	LaunchBooster = {
		vi = "Nhân tốc độ phóng tối đa của Launcher lên {launchSpeed}.",
		en = "Multiplies the Launcher's maximum launch speed by {launchSpeed}.",
	},
	FullForce = {
		vi = "Full Force: tăng tối đa {fullForceDamageBonus} sát thương khi HP đầy; bonus giảm tỷ lệ thuận khi HP giảm.",
		en = "Full Force: grants up to {fullForceDamageBonus} bonus damage at full HP; the bonus scales down with current HP.",
	},
	QuickReload = {
		vi = "Giảm {launchCooldown}s thời gian hồi chiêu phóng.",
		en = "Reduces launch cooldown by {launchCooldown}s.",
	},
	ThornArmor = {
		vi = "Phản lại {reflectDamage} sát thương nhận vào cho kẻ tấn công.",
		en = "Reflects {reflectDamage} of incoming damage back to the attacker.",
	},
	Regeneration = {
		vi = "Hồi cố định {healAmount} HP mỗi {tickInterval}s. Tăng thêm {healingReceivedBonus} lượng hồi phục từ các nguồn khác.",
		en = "Restores a fixed {healAmount} HP every {tickInterval}s and increases healing received from other sources by {healingReceivedBonus}.",
	},
}

function PetAbilityDisplayConfig.GetTemplate(abilityId: string?, languageCode: string?): string?
	if type(abilityId) ~= "string" then
		return nil
	end
	local entry = PetAbilityDisplayConfig.Descriptions[abilityId]
	if not entry then
		return nil
	end
	local locale = string.lower(languageCode or "en")
	local language = if string.sub(locale, 1, 2) == "vi" then "vi" else "en"
	return entry[language] or entry.en
end

return PetAbilityDisplayConfig
