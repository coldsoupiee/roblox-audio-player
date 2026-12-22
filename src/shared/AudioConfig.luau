--!strict
-- LOCATION: ReplicatedStorage > AudioPlayer > AudioConfig (ModuleScript)
-- This is the only file you need to edit.

export type Track = {
	Title: string,
	Credit: string,
	AssetId: number | { number }, -- Roblox audio asset ID, or a list of parts in order. 0 = not uploaded yet.
	Stream: string?, -- folder name inside music/ on GitHub. Only used in Studio.
}

local Tracks: { Track } = {
	{
		Title = "Jerky Event Sequence",
		Credit = "AI-generated music mix",
		AssetId = { 0, 0 }, -- IDs of "upload/JerkyEventSequence_1.ogg" and "_2.ogg", in this order
		Stream = "JerkyEventSequence",
	},
	{
		Title = "Dust Settles On Your Name (DMCA King Pt. 3)",
		Credit = "coldsoupiee, made with Suno",
		AssetId = 0, -- upload "upload/DMCAKingPt3.ogg" on the Creator Hub and paste the ID here
		Stream = "DMCAKingPt3",
	},
	{
		Title = "Vibe Ace",
		Credit = "Kevin MacLeod (incompetech.com), CC BY 4.0",
		AssetId = 0, -- upload "upload/VibeAce.ogg" on the Creator Hub and paste the ID here
		Stream = "VibeAce",
	},
	{
		Title = "Creator Hub sample track",
		Credit = "Asset used in the Roblox documentation",
		AssetId = 1835405646,
	},
}

return {
	Tracks = Tracks,
	Volume = 0.6,
	ShowPanel = true, -- panel with progress bar, buttons and volume

	SkipSeconds = 10, -- how far the back and forward buttons jump

	-- The repository must be public for this URL to work.
	-- If the download fails, the copy inside ServerStorage is used instead.
	StreamUrl = "https://raw.githubusercontent.com/coldsoupiee/roblox-audio-player/main/music/",
}
