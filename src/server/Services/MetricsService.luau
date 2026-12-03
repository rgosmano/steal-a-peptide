--!strict
-- MetricsService: Phase 9 custom events through Roblox AnalyticsService.
-- Events: first_grab_seconds, steal_attempt, steal_success, tug_result, fold_attempt, evolve,
-- session_end_reason. Never blocks gameplay; failures are swallowed.
local AnalyticsService = game:GetService("AnalyticsService")

local MetricsService = {}

function MetricsService.log(player: Player, eventName: string, value: number?, field1: string?)
	task.spawn(function()
		pcall(function()
			local fields = nil
			if field1 then
				fields = { [Enum.AnalyticsCustomFieldKeys.CustomField01.Name] = field1 }
			end
			AnalyticsService:LogCustomEvent(player, eventName, value or 1, fields)
		end)
	end)
end

return MetricsService
