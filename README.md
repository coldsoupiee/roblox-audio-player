# Roblox Audio Player

Plays music in Roblox at full quality with almost no script cost. It has two modes:

| Mode | Where it works | Quality | Script cost |
|---|---|---|---|
| **Native asset** (`AudioPlayer`) | Everywhere: PC, mobile, console, Studio | The file you uploaded | None, the engine decodes it |
| **PCM stream** (`AudioStreamWriter`) | **Roblox Studio only** | 48 kHz stereo, 40 dB signal-to-noise against the source | About 0.07 ms per frame at 60 FPS |

`AudioStreamWriter` lets Luau send raw samples to the engine. The [official documentation](https://create.roblox.com/docs/reference/engine/classes/AudioStreamWriter) says it can only be used in Roblox Studio, and not in Team Create sessions (checked on 2026-12-22). In a published game, music has to be an uploaded asset.

## Quick start

1. Open `RobloxAudioPlayer.rbxl` in Roblox Studio and press **Play**.
2. "Vibe Ace" starts as a PCM stream. The panel in the top right shows the mode, FPS and script time.

While this repository is private, the GitHub download fails and the copy stored in `ServerStorage.EmbeddedAudio` plays instead. Make the repository public to stream from GitHub.

## Playing your music in a published game

1. Open the [Creator Hub](https://create.roblox.com/dashboard/creations?activeTab=Audio) and upload `upload/VibeAce.ogg`.
2. Copy the asset ID.
3. In `ReplicatedStorage > AudioPlayer > AudioConfig`, set `AssetId` on that track.
4. If the game belongs to another account or group, give the game permission to use the audio.
5. Publish.

[Upload limits](https://create.roblox.com/docs/audio/assets): 2,000 free uploads per 30 days with a verified ID, 100 without. Files must be under 20 MB and 7 minutes.

Before publishing, you can delete `ServerStorage.EmbeddedAudio` (3.8 MB). It is only used in Studio.

## Adding a song to the Studio stream

```bash
python tools/encode.py "song.mp3" MySong
```

This needs ffmpeg, or `pip install imageio-ffmpeg`. It creates `music/MySong/` for the stream and `upload/MySong.ogg` for the Creator Hub. Push `music/`, then add the track to `AudioConfig` with `Stream = "MySong"`.

## Where each script goes

| Explorer location | Type | Job |
|---|---|---|
| `ReplicatedStorage > AudioPlayer > AudioConfig` | ModuleScript | Track list and settings |
| `ReplicatedStorage > AudioPlayer > StreamPlayer` | ModuleScript | Feeds the stream |
| `ReplicatedStorage > AudioPlayer > Adpcm` | ModuleScript | Decoder |
| `ReplicatedStorage > AudioPlayer > GetChunk` | RemoteFunction | Client asks the server for data |
| `ServerScriptService > AudioServer` | Script | Downloads from GitHub (Studio only) |
| `StarterPlayer > StarterPlayerScripts > AudioClient` | LocalScript | Playback and panel |
| `ServerStorage > EmbeddedAudio` | Folder | Offline copy of the stream |

To copy it into another place, move these items and turn on **Allow HTTP Requests** in Game Settings > Security.

## Building and testing

```bash
rojo build -o RobloxAudioPlayer.rbxl
tests/run.sh    # needs lune
```

The test decodes the whole song at 60, 30 and 20 FPS against a simulated engine buffer, including one lost download, and fails if there is any gap. The simulated buffer size is an assumption, because Roblox does not document the real one.

## Music credit

"Vibe Ace" by Kevin MacLeod ([incompetech.com](https://incompetech.com)), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Converted to other audio formats. Keep this credit visible in your game.

Only use music you have the rights to. Everything you play has to follow the Roblox Community Standards.
