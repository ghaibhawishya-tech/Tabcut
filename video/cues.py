"""Original synthesized UI cues and a quiet harmonic bed."""
import math
import random
import struct
import wave

rate = 44100
rng = random.Random(17)
events = [(6.1, 700, .24), (6.25, 1040, .25), (10.07, 850,.2),
          (14.08, 165,.43), (21.02, 515,.14), (24.1, 680,.23), (37.1, 390,.6)]
with wave.open("assets/cues.wav", "wb") as output:
    output.setparams((1, 2, rate, 0, "NONE", "not compressed"))
    frames = bytearray()
    for i in range(41 * rate):
        time = i / rate
        fade = min(1, time * 1.8, (41 - time) * 1.6)
        bed = sum(math.sin(2 * math.pi * note * time) for note in (65.4, 98, 130.8))
        value = .016 * fade * bed * (.55 + .45 * math.sin(time * 2.4) ** 2)
        for start, frequency, duration in events:
            delta = time - start
            if 0 <= delta < duration:
                envelope = min(1, delta / .012) * (1 - delta / duration) ** 3
                value += envelope * (.37 * math.sin(2 * math.pi * frequency * delta) + .06 * rng.uniform(-1, 1))
        frames.extend(struct.pack("<h", int(32767 * value)))
    output.writeframes(frames)
