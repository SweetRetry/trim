import math, struct, sys, wave
path, shape = sys.argv[1], sys.argv[2]
w = wave.open(path, 'wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(48000)
frames = bytearray(); i = 0
for part in sys.argv[3:]:
    freq, amp, seconds = map(float, part.split(','))
    for _ in range(int(48000 * seconds)):
        x = math.sin(2 * math.pi * freq * i / 48000)
        s = int(amp * 32767 * ((1 if x >= 0 else -1) if shape == 'square' else x)); i += 1
        frames += struct.pack('<hh', s, s)
w.writeframes(bytes(frames)); w.close()
