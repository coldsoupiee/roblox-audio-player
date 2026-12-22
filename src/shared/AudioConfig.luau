--!strict
-- LOCATION: ReplicatedStorage > AudioPlayer > AudioConfig (ModuleScript)
-- This is the only file you need to edit.

export type Track = {
	Title: string,
	Credit: string,
	AssetId: number, -- Roblox audio asset ID. 0 = not uploaded yet.
	Stream: string?, -- folder name inside music/ on GitHub. Only used in Studio.
}

local Tracks: { Track } = {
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
	ShowPanel = true, -- small panel with title, credit, FPS and buttons

	-- The repository must be public for this URL to work.
	-- If the download fails, the copy inside ServerStorage is used instead.
	StreamUrl = "https://raw.githubusercontent.com/coldsoupiee/roblox-audio-player/main/music/",
}
