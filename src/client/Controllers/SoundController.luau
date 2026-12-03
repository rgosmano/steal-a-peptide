--!strict
-- SoundController: SoundGroups (Music/SFX/UI/Ambience), pitch-jittered one-shots, pitch ladders,
-- adaptive music (lobby + chase in sync; chase crossfades in while you carry a stolen Pep),
-- and ducking under big stingers. Uploaded ids win; otherwise built-in fallback sounds play.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cues = require(Shared.Config.AudioConfig)

local State = require(script.Parent.Parent.State)

local SoundController = {}
local groups: { [string]: SoundGroup } = {}
local templates: { [string]: Sound } = {}
local music: { [string]: Sound } = {}
local ladderStep, ladderLast = 0, 0
local duckToken = 0

local function semis(n: number): number
	return 2 ^ (n / 12)
end

function SoundController.init()
	for _, name in { "Music", "SFX", "UI", "Ambience" } do
		local g = Instance.new("SoundGroup")
		g.Name = name
		g.Volume = if name == "Music" then State.settings.music else 1
		g.Parent = SoundService
		groups[name] = g
	end
	local folder = Instance.new("Folder")
	folder.Name = "SoundTemplates"
	folder.Parent = SoundService
	for name, cue in Cues do
		local id = if cue.id ~= "" then cue.id else cue.fallback
		if id then
			local s = Instance.new("Sound")
			s.Name = name
			s.SoundId = id
			s.Volume = cue.volume
			s.PlaybackSpeed = if cue.id ~= "" then 1 else (cue.speed or 1)
			s.SoundGroup = groups[cue.group]
			s.Looped = cue.looped == true
			s.Parent = folder
			templates[name] = s
		end
	end
	for _, name in { "MusicLobby", "MusicChase", "MusicRush", "MusicTug" } do
		local t = templates[name]
		if t then
			local m = t:Clone()
			m.Volume = if name == "MusicLobby" then t.Volume else 0
			m.Parent = SoundService
			music[name] = m
		end
	end
	State.settingsChanged:Connect(function()
		groups.Music.Volume = State.settings.music
		groups.SFX.Volume = if State.settings.sfx then 1 else 0
		groups.UI.Volume = if State.settings.sfx then 1 else 0
		groups.Ambience.Volume = if State.settings.sfx then 1 else 0
	end)
end

export type PlayOpts = { step: number?, jitter: number?, at: (BasePart | Vector3)?, volume: number? }

function SoundController.play(name: string, opts: PlayOpts?): Sound?
	local t = templates[name]
	if not t then
		return nil
	end
	local s = t:Clone()
	local step = (opts and opts.step) or 0
	local jitter = if opts and opts.jitter ~= nil then opts.jitter else 1
	s.PlaybackSpeed = t.PlaybackSpeed * semis(step + (math.random() * 2 - 1) * jitter)
	if opts and opts.volume then
		s.Volume = t.Volume * opts.volume
	end
	local at = opts and opts.at
	if typeof(at) == "Instance" then
		s.RollOffMaxDistance = 90
		s.Parent = at
	elseif typeof(at) == "Vector3" then
		local att = Instance.new("Attachment")
		att.WorldPosition = at
		att.Parent = Workspace.Terrain
		s.RollOffMaxDistance = 90
		s.Parent = att
		task.delay(6, function()
			att:Destroy()
		end)
	else
		s.Parent = SoundService
	end
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	-- long clips (thunder tails, stings) get to finish
	task.delay(math.max(8, t.TimeLength / math.max(s.PlaybackSpeed, 0.1) + 1), function()
		if s.Parent then
			s:Destroy()
		end
	end)
	return s
end

-- Weather beds: crossfade to the looped cue `name`, or fade out when nil. One bed at a time.
local ambient: Sound? = nil
function SoundController.ambience(name: string?)
	local old = ambient
	ambient = nil
	if old then
		TweenService:Create(old, TweenInfo.new(2), { Volume = 0 }):Play()
		task.delay(2.1, function()
			old:Destroy()
		end)
	end
	local t = if name then templates[name] else nil
	if t then
		local s = t:Clone()
		s.Looped = true
		s.Volume = 0
		s.Parent = SoundService
		s:Play()
		TweenService:Create(s, TweenInfo.new(2.5), { Volume = t.Volume }):Play()
		ambient = s
	end
end

-- Consecutive calls within `gap` seconds climb in pitch (coin combo ladder).
function SoundController.ladder(name: string, stepSize: number?, gap: number?, opts: PlayOpts?)
	local now = os.clock()
	if now - ladderLast > (gap or 0.4) then
		ladderStep = 0
	end
	ladderLast = now
	local o: PlayOpts = { step = ladderStep, jitter = 0, at = opts and opts.at, volume = opts and opts.volume }
	SoundController.play(name, o)
	ladderStep = math.min(ladderStep + (stepSize or 1), 14)
end

-- Plays a short chord in the music's key (C major): SFX that complement the music.
function SoundController.chord(name: string, root: number?, opts: PlayOpts?)
	local r = root or 0
	for i, interval in { 0, 4, 7 } do
		task.delay((i - 1) * 0.025, function()
			SoundController.play(name, { step = r + interval, jitter = 0, at = opts and opts.at, volume = opts and opts.volume })
		end)
	end
end

function SoundController.duck(seconds: number)
	duckToken += 1
	local token = duckToken
	local g = groups.Music
	TweenService:Create(g, TweenInfo.new(0.15), { Volume = State.settings.music * 0.5 }):Play()
	task.delay(seconds, function()
		if token == duckToken then
			TweenService:Create(g, TweenInfo.new(0.6), { Volume = State.settings.music }):Play()
		end
	end)
end

local function fade(name: string, on: boolean)
	local m = music[name]
	local t = templates[name]
	if not m or not t then
		return
	end
	local target = if on then t.Volume else 0
	if math.abs(m.Volume - target) > 0.01 then
		TweenService:Create(m, TweenInfo.new(0.4), { Volume = target }):Play()
	end
end

function SoundController.start()
	for _, m in music do
		m:Play() -- all layers start together so they stay in sync
	end
	task.spawn(function()
		while true do
			task.wait(0.25)
			local me = State.player
			local carryingId = me:GetAttribute("Carrying")
			local stolen = false
			if carryingId then
				local peps = Workspace:FindFirstChild("Peps")
				local model = peps and peps:FindFirstChild(carryingId)
				stolen = model ~= nil and model:GetAttribute("OwnerId") ~= me.UserId
			end
			local tug = me:GetAttribute("InTug") == true
			local rush = Workspace:GetAttribute("GoldenRush") == true
			fade("MusicTug", tug)
			fade("MusicRush", rush and not tug)
			fade("MusicChase", stolen and not tug and not rush)
			fade("MusicLobby", not tug and not rush)
		end
	end)
end

return SoundController
