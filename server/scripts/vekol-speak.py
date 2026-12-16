"""Speak one Sorani line with the local Vekol voice.

Weights live outside the repo at ~/.lani-voice/vekol (Revge, CC BY-NC 4.0).
They are a stand-in on this Mac. They are not shipped in the store app.
"""

import sys
import wave

from piper import PiperVoice
from piper_tts.config import SynthesisConfig


def main() -> None:
    model = sys.argv[1]
    out = sys.argv[2]
    text = sys.stdin.read().strip()
    if not text:
        sys.exit(2)
    voice = PiperVoice.load(model)
    # A little variation so a sentence is not one flat pitch.
    config = SynthesisConfig(
        noise_scale=0.72,
        noise_w_scale=0.85,
        length_scale=1.02,
        sentence_silence=0.12,
    )
    with wave.open(out, "wb") as wav:
        voice.synthesize_wav(text, wav, syn_config=config)


if __name__ == "__main__":
    main()
