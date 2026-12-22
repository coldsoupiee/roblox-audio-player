# Roblox Audio Player

Plays music in Roblox at full quality with almost no script cost. It has two modes:

| Mode | Where it works | Quality | Script cost |
|---|---|---|---|
| **Native asset** (`AudioPlayer`) | Everywhere: PC, mobile, console, Studio | The file you uploaded | None, the engine decodes it |
| **PCM stream** (`AudioStreamWriter`) | **Roblox Studio only** | 48 kHz stereo, 34 to 40 dB signal-to-noise against the source | About 0.08 ms per frame at 60 FPS |

`AudioStreamWriter` lets Luau send raw samples to the engine. The [official documentation](https://create.roblox.com/docs/reference/engine/classes/AudioStreamWriter) says it can only be used in Roblox Studio, and not in Team Create sessions (checked on 2026-12-22). In a published game, music has to be an uploaded asset.

## Quick start

1. Open `RobloxAudioPlayer.rbxl` in Roblox Studio and press **Play**.
2. The tracks play in order as PCM streams downloaded from this repository.

If the GitHub download fails, "Dust Settles On Your Name" and "Vibe Ace" play from the copy stored in `ServerStorage.EmbeddedAudio`. "Jerky Event Sequence" is too big for that copy, so it only comes from GitHub.

## Controls

| Control | What it does |
|---|---|
| Progress bar | Drag or tap to jump anywhere. The audio jumps when you let go |
| -10s / +10s | Jump back or forward. Change the amount with `SkipSeconds` in `AudioConfig` |
| Pause / Play | Pauses and resumes at the same spot |
| Prev | Restarts the track, or goes to the previous one in the first 3 seconds |
| Next | Next track |
| Volume bar | Changes the volume while you drag |
| Hide / Show | Collapses the panel to its title |

On a controller, the buttons can be selected. The two bars need a mouse or touch. Each player controls their own playback.

## Playing your music in a published game

1. Open the [Creator Hub](https://create.roblox.com/dashboard/creations?activeTab=Audio) and upload the files in `upload/`.
2. Copy each asset ID.
3. In `ReplicatedStorage > AudioPlayer > AudioConfig`, set `AssetId` on the matching track. If the track has several files (`_1`, `_2`), list the IDs in order: `AssetId = { 111, 222 }`.
4. If the game belongs to another account or group, give the game permission to use the audio.
5. Publish.

[Upload limits](https://create.roblox.com/docs/audio/assets): 2,000 free uploads per 30 days with a verified ID, 100 without. Files must be under 20 MB and 7 minutes.

Before publishing, you can delete `ServerStorage.EmbeddedAudio` (about 15 MB). It is only used in Studio.

## Adding a song to the Studio stream

```bash
python tools/encode.py "song.mp3" MySong
```

This needs ffmpeg, or `pip install imageio-ffmpeg`. It creates `music/MySong/` for the stream and `upload/MySong.ogg` for the Creator Hub, split into parts if the song is longer than 7 minutes. Push `music/`, then add the track to `AudioConfig` with `Stream = "MySong"`.

## Where each script goes

| Explorer location | Type | Job |
|---|---|---|
| `ReplicatedStorage > AudioPlayer > AudioConfig` | ModuleScript | Track list and settings |
| `ReplicatedStorage > AudioPlayer > StreamPlayer` | ModuleScript | Feeds the stream |
| `ReplicatedStorage > AudioPlayer > Adpcm` | ModuleScript | Decoder |
| `ReplicatedStorage > AudioPlayer > PlayerPanel` | ModuleScript | Progress bar, buttons and volume |
| `ReplicatedStorage > AudioPlayer > GetChunk` | RemoteFunction | Client asks the server for data |
| `ServerScriptService > AudioServer` | Script | Downloads from GitHub (Studio only) |
| `StarterPlayer > StarterPlayerScripts > AudioClient` | LocalScript | Playback and playlist |
| `ServerStorage > EmbeddedAudio` | Folder | Offline copy of the stream |

To copy it into another place, move these items and turn on **Allow HTTP Requests** in Game Settings > Security.

## Building and testing

```bash
rojo build -o RobloxAudioPlayer.rbxl
tests/run.sh                       # needs lune
TRACK=DMCAKingPt3 tests/run.sh     # another track
```

The test decodes a whole song at 60, 30 and 20 FPS against a simulated engine buffer, including one lost download, and fails if there is any gap. It also checks that seeking lands on the exact sample, and runs the client and panel against a fake Roblox API. The simulated buffer size is an assumption, because Roblox does not document the real one.

## Music credit

"Dust Settles On Your Name (DMCA King Pt. 3)" by coldsoupiee, made with Suno.

"Jerky Event Sequence": mix of AI-generated music.

"Vibe Ace" by Kevin MacLeod ([incompetech.com](https://incompetech.com)), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Converted to other audio formats. Keep the Kevin MacLeod credit visible in your game.

Only use music you have the rights to. Everything you play has to follow the Roblox Community Standards.
