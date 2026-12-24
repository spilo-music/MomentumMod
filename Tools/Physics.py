from collections import defaultdict
from math import isfinite
from struct import error, pack, unpack_from
from Models import integer, static_props


def convexes(data):
    if data[20:24] != b'VPHY' or data[92:96] != b'IVPS' or integer(data,8) != 1:
        raise ValueError('Unsupported physics solid')
    end = 20+integer(data,16)
    stack = [48+integer(data,80)]
    seen = set()
    while stack:
        node = stack.pop()
        if node < 96 or node+28 > end or node in seen:
            raise ValueError('Invalid hull tree')
        seen.add(node)
        right, relative = unpack_from('<ii',data,node)
        if right:
            stack.extend((node+28,node+right))
            continue
        hull = node+relative
        if hull < 96 or hull+16 > end:
            raise ValueError('Invalid convex hull')
        points = hull+integer(data,hull)
        count = unpack_from('<H',data,hull+12)[0]
        if count == 2:
            continue
        if count < 4 or count > 2048 or hull+16+16*count > end:
            raise ValueError('Invalid triangle count')
        payload = bytearray(pack('<I',count))
        for i in range(count):
            for index in unpack_from('<HxxHxxH',data,hull+20+16*i):
                offset = points+16*index
                if offset < 96 or offset+12 > end:
                    raise ValueError('Invalid physics vertex')
                x,y,z = unpack_from('<3f',data,offset)
                if not all(isfinite(v) and abs(v)<10000 for v in (x,y,z)):
                    raise ValueError('Invalid physics coordinate')
                payload.extend(pack('<3f',x/.0254,z/.0254,-y/.0254))
        yield payload


def write_hulls(path, table, read):
    groups = defaultdict(list)
    static_props(table,groups,solid_only=True)
    records = []
    for (model,skin),poses in groups.items():
        data = read(model[:-3]+'phy')
        if not data:
            print('Missing physics',model)
            continue
        try:
            pieces = list(convexes(data))
        except (ValueError,error) as reason:
            print('Skipped physics',model,reason)
            continue
        records.append(pack('<II',len(poses),len(pieces))+b''.join(poses+pieces))
    path.with_suffix('.hulls').write_bytes(pack('<4sI',b'MMH1',len(records))+b''.join(records))
