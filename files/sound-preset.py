#!/usr/bin/env python3
"""Writes the "Cinema Sound" preset for PulseEffects 4 (pe) or EasyEffects 7+ (ee).

    python3 sound-preset.py pe|ee OUTPUT.json BASS ECHO SURROUND     (levels 0-10, 5 = tuned default)

The chain, in order:
  equalizer     10 bands: deep sub-bass, punchy kick, less mud and boxiness,
                clearer voices, more air on top. 3 dB headroom so nothing clips.
  bass enhancer adds harmonics of the low notes, so bass is heard even on
                small laptop speakers.
  exciter       a little sparkle on the highs.
  stereo tools  wider stereo image, the "surround" feeling.
  reverb        a smooth room echo; low notes stay dry so bass does not get muddy.
  limiter       last, keeps the loudest peaks under -1 dB: no crackle at full volume.
"""
import json
import sys

fmt, out = sys.argv[1], sys.argv[2]
bass, echo, surround = (max(0, min(10, int(v))) for v in sys.argv[3:6])

# freq Hz, gain dB, Q, type
BANDS = [
    (22, 0.0, 0.7, "Hi-pass"),           # cut sub-sonic rumble speakers cannot play
    (40, 0.6 * bass, 0.8, "Bell"),       # sub-bass (movies, EDM)
    (80, 0.7 * bass, 0.9, "Bell"),       # kick drum punch
    (160, 0.2 * bass, 1.0, "Bell"),      # warmth
    (300, -2.0, 1.0, "Bell"),            # less mud
    (600, -1.0, 1.2, "Bell"),            # less boxy
    (2500, 1.5, 1.0, "Bell"),            # clear voices and dialogue
    (5000, 1.5, 1.0, "Bell"),            # presence
    (10000, 2.5, 0.7, "Hi-shelf"),       # air and detail
    (16000, 1.0, 0.7, "Bell"),           # shine
]

ON = {
    "equalizer": True,
    "bass_enhancer": bass > 0,
    "exciter": True,
    "stereo_tools": surround > 0,
    "reverb": echo > 0,
    "limiter": True,
}
ORDER = [p for p in ["equalizer", "bass_enhancer", "exciter", "stereo_tools", "reverb", "limiter"] if ON[p]]


def band(f, g, q, t):
    return {"gain": round(g, 2), "frequency": f, "q": q, "type": t,
            "mode": "RLC (BT)", "slope": "x2" if t == "Hi-pass" else "x1", "solo": False, "mute": False}


eq = {"mode": "IIR", "num-bands": len(BANDS), "input-gain": -3.0, "output-gain": 0.0, "split-channels": False,
      "left": {f"band{i}": band(*b) for i, b in enumerate(BANDS)},
      "right": {f"band{i}": band(*b) for i, b in enumerate(BANDS)}}
bass_enhancer = {"input-gain": 0.0, "output-gain": 0.0, "amount": round(0.8 * bass, 2), "harmonics": 7.5,
                 "scope": 110.0, "floor": 25.0, "blend": 0.0, "floor-active": True, "listen": False}
exciter = {"input-gain": 0.0, "output-gain": 0.0, "amount": 2.0, "harmonics": 6.0,
           "scope": 6500.0, "ceil": 16000.0, "blend": 0.0, "ceil-active": True, "listen": False}
stereo = {"input-gain": 0.0, "output-gain": 0.0, "balance-in": 0.0, "balance-out": 0.0, "softclip": False,
          "mutel": False, "muter": False, "phasel": False, "phaser": False, "mode": "LR > LR (Stereo Default)",
          "side-level": 0.0, "side-balance": 0.0, "middle-level": 0.0, "middle-panorama": 0.0,
          "stereo-base": round(0.06 * surround, 2), "delay": 0.0, "sc-level": 1.0, "stereo-phase": 0.0}
reverb = {"input-gain": 0.0, "output-gain": 0.0, "room-size": "Large/smooth",
          "decay-time": round(0.8 + 0.12 * echo, 2), "hf-damp": 6000.0, "diffusion": 0.6,
          "amount": round(-24.0 + 2.0 * echo, 2), "dry": 0.0, "predelay": 20.0,
          "bass-cut": 350.0, "treble-cut": 7000.0}

if fmt == "pe":
    # PulseEffects 4 writes every value as a string; plugins that are not listed stay off
    def s(v):
        if isinstance(v, bool):
            return "true" if v else "false"
        if isinstance(v, dict):
            return {k: s(x) for k, x in v.items()}
        return str(v)

    limiter = {"input-gain": 0.0, "limit": -1.0, "lookahead": 5.0, "release": 50.0,
               "asc": True, "asc-level": 0.5, "oversampling": 2}
    plugins = {"equalizer": eq, "bass_enhancer": bass_enhancer, "exciter": exciter,
               "stereo_tools": stereo, "reverb": reverb, "limiter": limiter}
    rest = ["autogain", "gate", "multiband_gate", "compressor", "multiband_compressor", "convolver",
            "crystalizer", "delay", "deesser", "crossfeed", "loudness", "maximizer", "filter", "pitch"]
    output = {"plugins_order": ORDER + [p for p in plugins if p not in ORDER] + rest}
    for name, cfg in plugins.items():
        output[name] = s({"state": ON[name], **cfg})
    preset = {"output": output}
else:
    # EasyEffects 7+: one instance of each plugin ("name#0"), real JSON types
    limiter = {"input-gain": 0.0, "output-gain": 0.0, "threshold": -1.0, "lookahead": 5.0,
               "attack": 5.0, "release": 50.0}
    plugins = {"equalizer": eq, "bass_enhancer": bass_enhancer, "exciter": exciter,
               "stereo_tools": stereo, "reverb": reverb, "limiter": limiter}
    output = {"blocklist": [], "plugins_order": [p + "#0" for p in ORDER]}
    for name in ORDER:
        output[name + "#0"] = {"bypass": False, **plugins[name]}
    preset = {"output": output}

with open(out, "w") as f:
    json.dump(preset, f, indent=4)
    f.write("\n")
