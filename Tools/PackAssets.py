from Physics import write_hulls
from io import BytesIO
from pathlib import Path
from struct import error, pack, unpack_from
from zipfile import ZipFile
from Models import integer, meshes, name, props
import re
import sys


def asset_path(key):
    return re.sub('/+', '/', key.lower().replace('\\', '/')).lstrip('/')


def texture(data, use_alpha):
    width, height, flags, frames = unpack_from('<HHIH', data, 16)
    fmt, levels, thumbnail, tw, th = unpack_from('<iBiBB', data, 52)
    channels = {0: 'rgba', 2: 'rgb', 3: 'bgr', 5: 'i', 6: 'ia', 11: 'argb', 12: 'bgra', 16: 'bgrx'}
    if not frames or flags & 0x4000 or (fmt not in channels and fmt not in (13, 15, 20)):
        raise ValueError(f'Unsupported VTF {fmt}')

    def size(w, h, kind):
        if kind in channels:
            return w*h*len(channels[kind])
        return ((w+3)//4)*((h+3)//4)*(8 if kind in (13, 20) else 16)

    start = integer(data, 12)
    if tw and th:
        start += size(tw, th, thumbnail)
    if integer(data, 8) >= 3:
        for i in range(integer(data, 68)):
            if data[80+i*8:83+i*8] == b'0\0\0':
                start = integer(data, 84+i*8)
    for i in range(1, levels):
        start += frames*size(max(1, width >> i), max(1, height >> i), fmt)
    length = size(width, height, fmt)
    if start < 0 or start+length > len(data):
        raise ValueError('Truncated VTF')
    pixels = bytearray(data[start:start+length])
    if fmt in channels:
        order = channels[fmt]
        rgba = bytearray(b'\xff')*(width*height*4)
        for i,channel in enumerate('rgba'):
            if channel == 'a' and not use_alpha:
                continue
            if channel != 'a' and 'i' in order:
                channel = 'i'
            if channel in order:
                rgba[i::4] = pixels[order.index(channel)::len(order)]
        return pack('<4i',width,height,0,len(rgba)) + rgba
    if fmt == 15 and not use_alpha:
        for i in range(8):
            pixels[i::16] = bytes([255 if i < 2 else 0]) * (length//16)
    return pack('<4i', width, height, fmt, length) + pixels


def build(path, files, table=None, shared=None):
    imported = table is not None
    data = path.read_bytes()

    def lump(index):
        start, length = unpack_from('<ii', data, 8+16*index)
        return data[start:start+length]

    archive = ZipFile(BytesIO(lump(40)))
    embedded = {asset_path(s): s for s in archive.namelist()}
    textures = {}

    def read(key):
        key = asset_path(key)
        if key in embedded:
            info = archive.getinfo(embedded[key])
            if info.file_size > 64*1024**2:
                return None
            return archive.read(info)
        if key in files:
            return files[key].read_bytes()
        if shared and shared.get(key):
            package, entry = shared[key]
            return package.read(entry)
        return None

    def material(key):
        key = 'materials/' + asset_path(key) + '.vmt'
        for _ in range(8):
            raw = read(key)
            if not raw:
                return 0
            text = re.sub(r'//[^\n]*', '', raw.decode(errors='ignore').lower()).replace('\\', '/')
            base = re.search(r'\$basetexture"?(?:\s*")([^"]+)"|\$basetexture"?\s+([^"\s}]+)', text)
            if base:
                key = 'materials/' + asset_path((base[1] or base[2]).strip()).removesuffix('.vtf') + '.vtf'
                alpha = bool(re.search(r'\$(alphatest|translucent)"?\s+"?1\b', text))
                variant = (key, alpha)
                if variant not in textures:
                    image = read(key)
                    if not image:
                        return 0
                    try:
                        payload = texture(image, alpha)
                    except ValueError:
                        if not imported:
                            raise
                        return 0
                    textures[variant] = (len(textures)+3, payload)
                return textures[variant][0]
            patch = re.search(r'include"?\s+"?([^"\s}]+)', text)
            if not patch:
                return 0
            key = patch[1]
        return 0

    if imported:
        write_hulls(path,table,read)

    strings, offsets, records = lump(43), lump(44), lump(2)
    materials = [material(name(strings, integer(offsets, integer(records, i+12)*4)))
                 for i in range(0, len(records), 32)]
    models = []
    total = 0
    groups = props(data, lump(35), lump(0),table)
    indices = 0
    for (model, skin), transforms in groups.items():
        model = asset_path(model)
        if not all(model[:-3]+suffix in files or model[:-3]+suffix in embedded for suffix in ('mdl', 'vvd', 'dx90.vtx')):
            print('Missing', model)
            continue
        try:
            parts = list(meshes(read, model, skin, material))
        except (ValueError, IndexError, error) as reason:
            if not imported:
                raise
            print('Skipped', model, reason)
            continue
        if not parts:
            continue
        models.append(pack('<2i', len(transforms), len(parts)) + b''.join(transforms+parts))
        total += len(transforms)
        indices += len(transforms)*sum(integer(part,8) for part in parts)
    with path.with_suffix('.pack').open('wb') as output:
        output.write(pack('<4s3i', b'MMP1', len(materials), len(textures), len(models)))
        output.write(pack(f'<{len(materials)}i', *materials))
        for _, payload in textures.values():
            output.write(payload)
        for payload in models:
            output.write(payload)
    print(path.stem, sum(bool(i) for i in materials), 'map materials,', len(textures), 'textures,', total, 'props',indices,'indices')


if __name__ == '__main__':
    root = Path(sys.argv[1])
    files = {str(f.relative_to(root)).lower(): f for folder in ('materials', 'models')
             for f in (root/folder).rglob('*') if f.is_file()}
    for path in Path(sys.argv[2]).glob('*.bsp'):
        build(path, files)
