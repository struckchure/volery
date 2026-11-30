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
