--!strict
-- All RemoteEvents in one place. The server creates them; clients wait for them.
-- Client -> server remotes carry INTENT only; every handler validates on the server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NAMES = {
	-- server -> client
	"Notify", -- (text: string, kind: string?)
	"Announce", -- (text: string, color: Color3?)
	"Fx", -- (kind: string, payload: {})
	"DataSync", -- (snapshot: {})
	"Tug", -- (phase: "start"|"update"|"end", payload: {})
	"Battle", -- (phase: "wait"|"start"|"fight"|"update"|"end"|"clear", payload: {}) Pep Battle Arena
	-- client -> server
	"RequestLock", -- ()
	"TugTap", -- ()
	"Purchase", -- (kind: string)
	"RenamePep", -- (pepId: string, name: string)
	"SellPep", -- (pepId: string)
	"ClaimTask", -- (index: number)
	"ClaimGift", -- (index: number)
	"WandFire", -- (aim: Vector3)
	"PutDown", -- () put down the Pep you're carrying
	"SetBuddy", -- (pepId: string)
	"FeedPep", -- (pepId: string)
	"RedeemCode", -- (code: string)
	"SetHat", -- (pepId: string, hat: string) "" = no hat
	"SetAcc", -- (pepId: string, acc: string) "" = no accessory
	"ThriftBuy", -- (slot: number) buy the accessory on that hanger in the Thrift Boutique
	"BattleTap", -- () one tap in your Pep battle (rate-capped and counted on the server)
	"BattleAction", -- (action: "warlock" | "leave") while waiting on a podium
	"LabLift", -- (action: "ride" | "buy", floor: number) at a Lab Lift console
	"Gacha", -- (action: "open" | "robux" | "banked", tier: string) at Professor Posy's Capsule Lab
	"Bonus", -- (action: "spin") at the Lucky Wheel
	"Fishing", -- (action: "go" | "buy" | "cast" | "reel" | "leave", arg) with Finn / at the Pinktide Pond
	"Market", -- (action: "go" | "home" | "claim" | "close" | "list" | "unlist" | "buy" | "lock", ...) Lirien / the Trading Hub
	"AdminCommand", -- (cmd: string, arg: string?) — admins only, checked on the server
	"Settings", -- (key: string, value: any) (reserved)
}

local Remotes = {}

function Remotes.setup()
	assert(RunService:IsServer(), "Remotes.setup is server-only")
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end
	for _, name in NAMES do
		if not folder:FindFirstChild(name) then
			local r = Instance.new("RemoteEvent")
			r.Name = name
			r.Parent = folder
		end
	end
end

function Remotes.get(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild("Remotes")
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
