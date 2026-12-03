--!strict
-- AudioConfig: every cue from docs/MARKETING.md "Music & SFX list".
-- `id` = your uploaded asset (rbxassetid://...). Leave "" until uploaded (Phase 7 — needs the
-- owner's ID-verified Roblox account). `fallback` = a sound that ships inside the Roblox client
-- (rbxasset://) so the greybox is audible today. Music has no fallback on purpose.

export type Cue = {
	id: string,
	fallback: string?,
	volume: number,
	group: string, -- "Music" | "SFX" | "UI" | "Ambience"
	looped: boolean?,
	speed: number?, -- base PlaybackSpeed for the fallback, so one sample can play several roles
}

local PING = "rbxasset://sounds/electronicpingshort.wav"
local CLICK = "rbxasset://sounds/button.wav"
-- swoosh.wav is not shipped to play clients ("Asset is not approved"), so the falling-wind sound
-- every character already loads stands in for whooshes.
local SWOOSH = "rbxasset://sounds/action_falling.mp3"
local JUMP = "rbxasset://sounds/action_jump.mp3"
local LAND = "rbxasset://sounds/action_jump_land.mp3"
local SPLASH = "rbxasset://sounds/impact_water.mp3"
local FAST = "rbxasset://sounds/clickfast.wav"

local Cues: { [string]: Cue } = {
	-- Music (adaptive: lobby + chase play in sync, chase crossfades in while carrying a stolen Pep)
	MusicLobby = { id = "", volume = 0.45, group = "Music", looped = true },
	MusicChase = { id = "", volume = 0.45, group = "Music", looped = true },
	MusicRush = { id = "", volume = 0.5, group = "Music", looped = true },
	MusicTug = { id = "", volume = 0.5, group = "Music", looped = true },

	-- Stingers
	GoldenSiren = { id = "", fallback = PING, volume = 0.6, group = "SFX", speed = 0.5 },
	FoldFanfare = { id = "", fallback = PING, volume = 0.7, group = "SFX", speed = 0.8 },
	EvolveLaunch = { id = "", fallback = SWOOSH, volume = 0.8, group = "SFX", speed = 0.4 },
	EvolveLand = { id = "", fallback = LAND, volume = 0.9, group = "SFX", speed = 0.6 },
	HeistComplete = { id = "", fallback = PING, volume = 0.7, group = "SFX", speed = 1.2 },
	Aww = { id = "", fallback = SWOOSH, volume = 0.5, group = "SFX", speed = 0.55 },
	StealAlarm = { id = "", fallback = FAST, volume = 0.7, group = "SFX", speed = 1.4 },

	-- Core action SFX (3 rarity variants for grab are produced by pitch: see GameConfig.Rarities.pitch)
	GrabNote = { id = "", fallback = PING, volume = 0.55, group = "SFX", speed = 1.0 },
	BankThunk = { id = "", fallback = LAND, volume = 0.8, group = "SFX", speed = 0.9 },
	BankChord = { id = "", fallback = PING, volume = 0.35, group = "SFX", speed = 0.75 },
	CoinTing = { id = "", fallback = PING, volume = 0.4, group = "SFX", speed = 1.5 },
	MembraneBoing = { id = "", fallback = JUMP, volume = 0.8, group = "SFX", speed = 0.7 },
	SlimeSquelch = { id = "", fallback = SPLASH, volume = 0.6, group = "SFX", speed = 1.3 },
	ConfettiPop = { id = "", fallback = FAST, volume = 0.7, group = "SFX", speed = 0.8 },
	PepSqueak = { id = "", fallback = PING, volume = 0.35, group = "SFX", speed = 2.2 },
	Burp = { id = "", fallback = SWOOSH, volume = 0.9, group = "SFX", speed = 0.3 },
	TugTap = { id = "", fallback = FAST, volume = 0.4, group = "SFX", speed = 1.0 },
	Poof = { id = "", fallback = SWOOSH, volume = 0.4, group = "SFX", speed = 1.4 },
	WeatherChime = { id = "", fallback = PING, volume = 0.6, group = "SFX", speed = 0.65 },
	MutateSparkle = { id = "", fallback = PING, volume = 0.45, group = "SFX", speed = 1.8 },
	GiftOpen = { id = "", fallback = PING, volume = 0.7, group = "SFX", speed = 1.1 },
	TaskDone = { id = "", fallback = PING, volume = 0.6, group = "SFX", speed = 0.9 },

	-- UI
	UIClick = { id = "", fallback = CLICK, volume = 0.5, group = "UI" },
	UIHover = { id = "", fallback = CLICK, volume = 0.15, group = "UI", speed = 1.6 },
	UIBack = { id = "", fallback = CLICK, volume = 0.4, group = "UI", speed = 0.8 },

	-- Weather & event sounds (WeatherController). Roblox's licensed library audio, free to use in
	-- any experience: Pro Sound Effects (SFX) and APM Music (stings). docs/audio-provenance.csv.
	-- Beds loop under a weather look and crossfade (SoundController.ambience).
	AmbRainStorm = { id = "rbxassetid://9112853563", volume = 0.5, group = "Ambience", looped = true },
	AmbRain = { id = "rbxassetid://9112857056", volume = 0.4, group = "Ambience", looped = true },
	AmbWind = { id = "rbxassetid://9114057128", volume = 0.45, group = "Ambience", looped = true },
	AmbLava = { id = "rbxassetid://9112823197", volume = 0.5, group = "Ambience", looped = true },
	Thunder = { id = "rbxassetid://9120019293", volume = 0.7, group = "SFX" },
	MeteorWhoosh = { id = "rbxassetid://9114159112", volume = 0.45, group = "SFX" },
	GeyserBurst = { id = "rbxassetid://9114438917", volume = 0.6, group = "SFX" },
	CoinShower = { id = "rbxassetid://9113849583", volume = 0.35, group = "SFX" },
	-- short stings when a look begins
	StingGolden = { id = "rbxassetid://106481895139409", volume = 0.6, group = "SFX" },
	StingCoins = { id = "rbxassetid://1839881844", volume = 0.55, group = "SFX" },
	StingLuck = { id = "rbxassetid://1841180330", volume = 0.5, group = "SFX" },
	StingBandit = { id = "rbxassetid://9041915227", volume = 0.55, group = "SFX" },
	StingRainbow = { id = "rbxassetid://1841324020", volume = 0.5, group = "SFX" },
	StingCandy = { id = "rbxassetid://9045119921", volume = 0.55, group = "SFX" },
	StingGalaxy = { id = "rbxassetid://87681931953984", volume = 0.5, group = "SFX" },
}

return Cues
