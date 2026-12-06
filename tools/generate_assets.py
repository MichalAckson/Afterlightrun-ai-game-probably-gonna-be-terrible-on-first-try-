#!/usr/bin/env python3
"""Generate original procedural visuals, a mipmapped atlas, engine audio and radio cast WAVs."""
from pathlib import Path
import math
import random
import shutil
import struct
import subprocess
import wave
from array import array

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
TEX = ROOT / "assets" / "textures"
AUDIO = ROOT / "assets" / "audio"
TEX.mkdir(parents=True, exist_ok=True)
AUDIO.mkdir(parents=True, exist_ok=True)
random.seed(240612)
RATE = 22050


def make_atlas():
    tile = 256
    atlas = Image.new("RGBA", (512, 512), (0, 0, 0, 255))

    asphalt = Image.new("RGBA", (tile, tile))
    pixels = asphalt.load()
    for y in range(tile):
        for x in range(tile):
            n = random.randint(-15, 15)
            seam = 7 if y % 64 < 2 else 0
            pixels[x, y] = (57 + n - seam, 63 + n - seam, 73 + n - seam, 255)

    facade = Image.new("RGBA", (tile, tile), (79, 91, 111, 255))
    draw = ImageDraw.Draw(facade)
    for row in range(5):
        for column in range(4):
            x, y = 13 + column * 61, 14 + row * 48
            draw.rectangle((x, y, x + 39, y + 29), fill=(18, 36, 53, 255),
                           outline=(142, 151, 165, 255), width=3)

    grass = Image.new("RGBA", (tile, tile))
    pixels = grass.load()
    for y in range(tile):
        for x in range(tile):
            n = random.randint(-18, 18)
            pixels[x, y] = (34 + n, 76 + n * 2, 48 + n, 255)

    concrete = Image.new("RGBA", (tile, tile), (119, 126, 135, 255))
    draw = ImageDraw.Draw(concrete)
    for y in range(0, tile, 32):
        draw.line((0, y, tile, y), fill=(85, 94, 105, 255), width=2)
    for x in range(0, tile, 32):
        draw.line((x, 0, x, tile), fill=(91, 99, 111, 255), width=2)

    atlas.paste(asphalt, (0, 0))
    atlas.paste(facade, (256, 0))
    atlas.paste(grass, (0, 256))
    atlas.paste(concrete, (256, 256))
    return atlas


def write_ktx(image, path):
    magic = b"\xABKTX 11\xBB\r\n\x1A\n"
    header = struct.pack("<13I", 0x04030201, 0x1401, 1, 0x1908, 0x8058,
                         0x1908, 512, 512, 0, 0, 1, 10, 0)
    output = bytearray(magic + header)
    mip = image
    for level in range(10):
        data = mip.tobytes()
        output.extend(struct.pack("<I", len(data)))
        output.extend(data)
        while len(output) % 4:
            output.append(0)
        if level < 9:
            mip = mip.resize((max(1, mip.width // 2), max(1, mip.height // 2)),
                             Image.Resampling.BOX)
    path.write_bytes(output)


def make_sky():
    width, height = 512, 256
    image = Image.new("RGB", (width, height))
    pixels = image.load()
    top = (13, 22, 43)
    mid = (52, 62, 86)
    horizon = (191, 105, 69)
    low = (35, 43, 57)
    for y in range(height):
        t = y / (height - 1)
        if t < 0.57:
            k = t / 0.57
            a, b = top, mid
        elif t < 0.78:
            k = (t - 0.57) / 0.21
            a, b = mid, horizon
        else:
            k = (t - 0.78) / 0.22
            a, b = horizon, low
        base = tuple(int(a[c] * (1.0 - k) + b[c] * k) for c in range(3))
        for x in range(width):
            glow = max(0.0, 1.0 - abs(x - width * 0.57) / (width * 0.34))
            glow *= math.exp(-((t - 0.74) / 0.095) ** 2)
            pixels[x, y] = tuple(min(255, int(base[c] + glow * (29, 20, 11)[c])) for c in range(3))
    draw = ImageDraw.Draw(image)
    for _ in range(82):
        x = random.randrange(width)
        y = random.randrange(12, 132)
        r = random.choice([1, 1, 1, 2])
        draw.ellipse((x-r, y-r, x+r, y+r), fill=(177, 190, 207))
    # Distant low skyline silhouettes add scale without extra 3D draw calls.
    x = 0
    while x < width:
        block_w = random.randint(7, 22)
        block_h = random.randint(7, 23)
        draw.rectangle((x, 183-block_h, x+block_w, 188), fill=(27, 34, 48))
        x += block_w + random.randint(2, 7)
    image.save(TEX / "afterlight_sky.png")


def make_road_grain():
    image = Image.new("RGB", (256, 256))
    px = image.load()
    for y in range(256):
        for x in range(256):
            n = random.randint(-13, 13)
            band = 4 if (x + y * 3) % 93 < 2 else 0
            px[x, y] = (76 + n - band, 82 + n - band, 93 + n - band)
    image.save(TEX / "road_grain.png")


def write_engine():
    count = int(RATE * 2.5)
    samples = []
    for i in range(count):
        t = i / RATE
        modulation = 0.5 + 0.5 * math.sin(2 * math.pi * 0.33 * t)
        frequency = 46 + 12 * modulation
        value = (0.42 * math.sin(2 * math.pi * frequency * t)
                 + 0.20 * math.sin(4 * math.pi * frequency * t)
                 + 0.09 * math.sin(6 * math.pi * frequency * t))
        fade = min(1.0, i / (RATE * 0.08), (count - i) / (RATE * 0.08))
        samples.append(int(max(-1, min(1, value * fade)) * 32767))
    with wave.open(str(AUDIO / "engine_loop.wav"), "wb") as wav:
        wav.setnchannels(1)
        wav.setsampwidth(2)
        wav.setframerate(RATE)
        wav.writeframes(struct.pack("<" + "h" * len(samples), *samples))


def radio_process(path):
    """Band-limit speech and add very quiet radio hiss for a consistent comms sound."""
    with wave.open(str(path), "rb") as source:
        channels = source.getnchannels()
        width = source.getsampwidth()
        rate = source.getframerate()
        raw = source.readframes(source.getnframes())
    if width != 2 or channels != 1:
        return
    samples = array("h")
    samples.frombytes(raw)
    high_alpha = 0.925
    low_alpha = 0.56
    previous_input = 0.0
    previous_high = 0.0
    previous_low = 0.0
    output = array("h")
    for sample in samples:
        current = float(sample)
        high = high_alpha * (previous_high + current - previous_input)
        low = previous_low + (1.0 - low_alpha) * (high - previous_low)
        hiss = random.uniform(-48.0, 48.0)
        value = int(max(-32767, min(32767, low * 1.18 + hiss)))
        output.append(value)
        previous_input = current
        previous_high = high
        previous_low = low
    with wave.open(str(path), "wb") as target:
        target.setnchannels(1)
        target.setsampwidth(2)
        target.setframerate(rate)
        target.writeframes(output.tobytes())


def synth_voice(path, voice, speed, pitch, text):
    speaker = shutil.which("espeak-ng") or shutil.which("espeak")
    if speaker:
        subprocess.run(
            [speaker, "-v", voice, "-s", str(speed), "-p", str(pitch),
             "-a", "165", "-w", str(path), text],
            check=True,
        )
        radio_process(path)
    else:
        # A valid silent fallback keeps the build deterministic on minimal runners.
        with wave.open(str(path), "wb") as wav:
            wav.setnchannels(1)
            wav.setsampwidth(2)
            wav.setframerate(RATE)
            wav.writeframes(b"\x00\x00" * RATE)


def write_dialogue():
    lines = [
        ("dispatcher_intro.wav", "en-us+f3", 146, 47,
         "Mara here. Three relays, one storm. Keep the last line alive. I'll stay with you."),
        ("tech_echo.wav", "en-us+m3", 137, 31,
         "Ivo at the tram depot. The shelter line is still alive. Don't let the storm take it."),
        ("dispatcher_mid.wav", "en-us+f3", 139, 43,
         "I'm hearing a voice from Breakwater House. That line should be dead. Keep moving."),
        ("dispatcher_reveal.wav", "en-us+f3", 137, 40,
         "That's my father's lighthouse beacon. He left it running for a reason."),
        ("dispatcher_final.wav", "en-us+f3", 145, 48,
         "You brought the city back. Now we can reach the people still waiting beyond the coast."),
    ]
    for filename, voice, speed, pitch, text in lines:
        synth_voice(AUDIO / filename, voice, speed, pitch, text)


def main():
    atlas = make_atlas()
    atlas.save(TEX / "afterlight_atlas.png")
    write_ktx(atlas, TEX / "afterlight_atlas.ktx")
    make_sky()
    make_road_grain()
    write_engine()
    write_dialogue()
    print("Generated procedural atlas, sky panorama, road grain, engine loop and five radio performances.")


if __name__ == "__main__":
    main()
