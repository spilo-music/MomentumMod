from pathlib import Path
from struct import unpack_from, pack_into
from zipfile import ZipFile
from tempfile import TemporaryDirectory
import argparse
import lzma
import re
import shutil
import json
from io import BytesIO
from PackAssets import asset_path, build


TRAINING_STARTS = {
    'BhopMomTrainingBeta': 'TELE_LEVEL_1',
    'SurfMomTraining': 'beginner_dont_fall',
    'DfMomentumTraining': 'circlejumptraining1',
    'SjMomTraining': 'basic_vertical_1',
}


def section(source, index):
    offset, length, version, original = unpack_from('<4I',source,8+16*index)
    if offset + length > len(source):
        raise ValueError('Section outside map')
    data = source[offset:offset+length]
    return version, decompress(data, original)


def decompress(data, original):
    if original:
        if data[:4] != b'LZMA' or original > 160*1024**2:
            raise ValueError('Unsupported section compression')
        header = data[12:17] + data[4:8] + bytes(4)
        stream = lzma.LZMADecompressor(format=lzma.FORMAT_ALONE, memlimit=128*1024**2)
        data = stream.decompress(header + data[17:], max_length=original+1)
        if len(data) != original:
            raise ValueError('Incomplete map section')
    return data


def prop_table(source):
    directory = section(source,35)[1]
    if not directory:
        return bytes(4)
    for i in range(unpack_from('<I',directory)[0]):
        tag, flags, version, offset, length = unpack_from('<4sHHII',directory,4+16*i)
        if tag != b'prps' or length <= 12:
            continue
        if version not in (9,10,11,12,13) or offset >= len(source):
            raise ValueError('Unsupported static prop table')
        if flags & 1:
            compressed = unpack_from('<I',source,offset+8)[0]
            return decompress(source[offset:offset+17+compressed],length)
        return source[offset:offset+length]
    return bytes(4)


def prepare(source, path):
    if source[:4] != b'VBSP' or unpack_from('<I',source,4)[0] not in (20,21,25):
        raise ValueError('Unsupported map format')
    data = bytearray(source[:8]+bytes(1024)+source[1032:1036])
    for index in (0,1,2,3,5,6,7,8,10,12,13,14,17,18,19,26,33,40,43,44,45,53,58):
        if index in (53,58) and unpack_from('<I',source,12+16*8)[0]:
            continue
        version, part = section(source,index)
        if len(data)+len(part) > 512*1024**2:
            raise ValueError('Oversized map')
        data.extend(bytes(-len(data)%4))
        pack_into('<4I',data,8+16*index,len(data),len(part),version,0)
        data.extend(part)
    path.write_bytes(data)
    return prop_table(source)


def save_zones(path, zones):
    path.with_suffix('.json').write_text(json.dumps(zones))
    try:
        segments = zones['tracks']['main']['zones']['segments']
        target = segments[0]['checkpoints'][0]['regions'][0]['teleDestTargetname']
    except (KeyError, IndexError, TypeError):
        return
    if isinstance(target,str) and re.fullmatch(r'[A-Za-z0-9_ -]{1,128}',target):
        path.with_suffix('.start').write_text(target)


def import_maps(archive, output, root):
    files = {str(f.relative_to(root)).lower(): f for folder in ('materials','models')
             for f in (root/folder).rglob('*') if f.is_file()}
    output.mkdir(parents=True,exist_ok=True)
    with ZipFile(archive) as source, TemporaryDirectory(dir=output) as temp:
        shared = {}
        pending = []
        for entry in source.infolist():
            match = re.fullmatch(r'maps/([A-Za-z0-9_]+)\.bsp', entry.filename)
            if not match or entry.file_size>128*1024**2:
                continue
            stem = match[1]
            name = ''.join(word.capitalize() for word in stem.split('_'))
            if not name or name.lower() in ('triggertests','cubemaptest','shadertest'):
                continue
            path = Path(temp)/(name+'.bsp')
            print(name,flush=True)
            table = prepare(source.read(entry),path)
            pending.append((path,table,stem))
            with path.open('rb') as stream:
                stream.seek(8+40*16)
                offset, length = unpack_from('<II',stream.read(8))
                stream.seek(offset)
                package = ZipFile(BytesIO(stream.read(length)))
            for item in package.infolist():
                key = asset_path(item.filename)
                if not key.startswith('materials/') or not key.endswith(('.vmt','.vtf')):
                    continue
                if item.file_size > 64*1024**2:
                    continue
                if key not in shared:
                    shared[key] = (package,item)
                elif shared[key] and shared[key][1].CRC != item.CRC:
                    shared[key] = None
        for path,table,stem in pending:
            name = path.stem
            build(path,files,table,shared)
            if name in TRAINING_STARTS:
                path.with_suffix('.start').write_text(TRAINING_STARTS[name])
            zone = 'maps/zones/online/'+stem+'.json'
            if zone in source.namelist() and source.getinfo(zone).file_size <= 16*1024**2:
                zones = json.loads(source.read(zone))
                save_zones(path,zones)
            for suffix in ('.start','.json'):
                if not path.with_suffix(suffix).exists():
                    (output/(name+suffix)).unlink(missing_ok=True)
            for item in Path(temp).glob(name+'.*'):
                shutil.move(str(item),output/item.name)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('archive',type=Path)
    parser.add_argument('output',type=Path)
    parser.add_argument('--content',type=Path,default=Path(__file__).resolve().parents[2]/'game/mp/game/momentum')
    args = parser.parse_args()
    import_maps(args.archive,args.output,args.content)
