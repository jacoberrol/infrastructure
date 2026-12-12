# sense

Physical checks for Home Assistant: did the light actually turn on, did the
speaker actually make a sound? HA's reported state comes from the integration
(the Hue bridge, Sonos) and can be wrong, so these use the Mac's camera and
microphone to observe the room directly.

| Script | Checks | Uses |
|---|---|---|
| `light_check.py` | A light (or a switch driving one) turns off and on from HA | camera |

## Toolchain

macOS only. Everything runs on the laptop; the HA side is the existing SSH
add-on (same access as `hactl`).

| Tool | Install | Used for |
|---|---|---|
| `imagesnap` | `brew install imagesnap` | Capturing a still from the built-in camera (`imagesnap -w 1.5 frame.jpg`; `-w` lets auto-exposure settle) |
| `sips` | built into macOS | Cropping, resizing and converting frames to BMP for analysis |
| `sox` (`rec`, `play`) | `brew install sox` | Recording from the microphone and generating or playing test tones, for audio checks |
| `python3` | built into macOS / Xcode CLT | The check scripts (stdlib only, no packages) |
| `ssh` | built in | Calling the HA REST API from the SSH add-on, which has `SUPERVISOR_TOKEN`, so no HA token is needed on the laptop |

### macOS permissions

The first camera or microphone capture triggers a macOS prompt for the
terminal app (Terminal, iTerm, VS Code, ...). Allow it once. If it was denied,
re-enable it under System Settings > Privacy & Security > Camera / Microphone.
A denied microphone records pure silence (all zeros) rather than failing, and
a denied camera fails in `imagesnap`.

### Audio gotchas

- **Input level.** macOS input volume applies to `rec`. It was set to 27%,
  which made a 1 kHz tone from the laptop's own speaker barely register.
  Check it with `osascript -e 'get volume settings'`, raise it for a test with
  `osascript -e 'set volume input volume 80'`, and put it back afterwards.
- **Output mute.** Doesn't matter for Sonos (audio comes from the speaker, not
  the Mac), but it does for a self-test played from the laptop.
- **Detecting a tone.** Play a known tone (e.g. 1 kHz sine,
  `sox -n -r 48000 -c 1 tone.wav synth 3 sine 1000 vol 0.3`) and compare the
  RMS of the recording band-passed around it against a silent baseline:
  `sox rec.wav -n sinc 950-1050 stat`. Room noise and speech don't produce a
  steady peak there. In testing, the laptop speaker's tone was ~45x the
  background in that band.

## light_check.py

```
python3 light_check.py light.living_room --cycles 3
python3 light_check.py switch.kitchen_switch     # smart wall switch
```

1. **Calibrate.** Twice, turns the light off and on through HA, taking a frame
   after each. The 8x8 patch (at 480x270) that brightens most in *both* pairs
   is the bulb; the threshold is halfway between its off and on levels. Using
   both pairs means a chair moved or a person walking past between frames
   can't be mistaken for the light.
2. **Cycle.** Turns the light off and on N times, and after each change checks
   that HA's state *and* the camera both match what was asked.

Exits 0 if everything agrees, 1 on any mismatch, 2 if calibration can't find
the light. Frames are kept (`--out`, default a temp dir) so failures can be
looked at.

Tips:
- Frame the bulb itself, or a surface it lights strongly (for a recessed
  ceiling light, the area under it), and don't move the laptop during a run.
  Someone moving in the background is fine; someone blocking the light isn't.
- The laptop can be turned to face a different light between runs: the bulb is
  found again on every run.
- Daylight is fine as long as the bulb is visible. The living room lamp
  measured ~142 off and ~220 on with the shades backlit at midday.
- Calibration itself switches the light, so it only succeeds if HA control is
  at least mostly working. If it exits 2, check the light from HA by hand.
