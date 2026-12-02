# Audio fixtures

`sine440.ogg` is an original Volery fixture for the Phase 10 audio first slice
(tasks/16-11-26-phase-10-audio-first-slice-plan.md): a 0.5 s, 440 Hz sine at
amplitude 0.5, the same on both channels. It was generated, not downloaded,
and is dedicated to the public domain under CC0 1.0:
https://creativecommons.org/publicdomain/zero/1.0/

Command (FFmpeg 9.1, Homebrew, macOS; its built-in experimental `vorbis`
encoder, with metadata stripped and bit-exact flags so reruns give the same
bytes):

```
ffmpeg -f lavfi -i "aevalsrc=0.5*sin(2*PI*440*t):s=48000:d=0.5:c=stereo" \
  -c:a vorbis -strict experimental -ac 2 -map_metadata -1 \
  -fflags +bitexact -flags:a +bitexact sine440.ogg
```

| | |
|---|---|
| File | 5733 bytes, SHA-256 `e928acf71c8e700a5b7eaff76e08523c764c8fd7976f9881b566d3624c3f028f` |
| Decoded by `volery.internal.stb_vorbis` (stb_vorbis v1.25) | 24000 frames, 48000 Hz, 2 channels, interleaved f32 |
| Peak (absolute, all samples) | 0.505354 |
| RMS (all samples) | 0.353457 (ideal 0.5/√2 = 0.353553) |

Lossy encoding is not bit-identical across decoders: tests compare peak within
0.02 of 0.5 and RMS within 0.01 of 0.35355, and channels within 0.01 of each
other. FFmpeg's own decoder reports 24576 frames (it does not trim the last
packet to the final granule position) with the same peak (−5.93 dBFS).

## sine440.wav

`sine440.wav` is an original Volery fixture for the WAV decoder (Phase 10
T10k, `volery.internal.dr_wav`, built with `-d volery_wav`): a 0.25 s,
440 Hz sine at amplitude 0.5, the same on both channels, 16-bit PCM. It was
generated, not downloaded, and is dedicated to the public domain under CC0
1.0, like `sine440.ogg`.

Command (FFmpeg 9.1, Homebrew, macOS; metadata stripped and bit-exact flags,
so reruns give the same bytes):

```
ffmpeg -f lavfi -i "aevalsrc=0.5*sin(2*PI*440*t):s=48000:d=0.25:c=stereo" \
  -c:a pcm_s16le -ac 2 -map_metadata -1 -fflags +bitexact -flags:a +bitexact \
  sine440.wav
```

| | |
|---|---|
| File | 48044 bytes (44-byte RIFF header), SHA-256 `9521327d4d77fd13d0fd3de3176ef21616b8fe0f7a2a95a61a3aa37342e27452` |
| Decoded by `volery.internal.dr_wav` (dr_wav v0.14.6) | 12000 frames, 48000 Hz, 2 channels, interleaved f32 (`s16 / 32768`) |
| Peak (absolute, all samples) | 0.5 (16384 / 32768) |
| RMS (all samples) | 0.353553 (Python's `wave` module, the same scaling) |
| Frame 1 (both channels) | 943 / 32768 = 0.028778 |

PCM is lossless: tests compare peak and RMS within 1e-6.
