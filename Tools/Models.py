from struct import unpack_from, pack
from collections import defaultdict
import re


def integer(data, offset):
    return unpack_from('<i', data, offset)[0]


def name(data, offset):
    return data[offset:data.index(b'\0', offset)].decode().lower().replace('\\', '/')


def props(data, directory, entities):
    groups = defaultdict(list)
    for i in range(integer(directory, 0)):
        key, _, version, start, size = unpack_from('<4sHHii', directory, 4 + 16*i)
        if key != b'prps' or version != 10:
            continue
        count = integer(data, start)
        names = [name(data, start + 4 + 128*j) for j in range(count)]
        offset = start + 4 + 128*count
        offset += 4 + 2*integer(data, offset)
        total = integer(data, offset)
        if not total:
            continue
        stride, remainder = divmod(start + size - offset - 4, total)
        if remainder or stride < 36:
            raise ValueError('Invalid prop table')
        for j in range(total):
            entry = offset + 4 + j*stride
            model = names[unpack_from('<H', data, entry+24)[0]]
            groups[model, integer(data, entry+32)].append(data[entry:entry+24])
    for block in re.findall(rb'\{[^{}]*\}', entities):
        fields = dict(re.findall(r'"([^"]+)"\s*"([^"]*)"', block.decode(errors='replace')))
        model = fields.get('model', '').lower()
        if model.endswith('.mdl') and fields.get('classname', '').startswith('prop_'):
            transform = fields['origin'] + ' ' + fields.get('angles', '0 0 0')
            groups[model, int(fields.get('skin', 0))].append(pack('<6f', *map(float, transform.split())))
    return groups


def vertex_table(vvd):
    count, table, base = unpack_from('<3i', vvd, 48)
    if not count:
        return range(integer(vvd, 16))
    result = []
    for i in range(count):
        _, start, length = unpack_from('<3i', vvd, table + 12*i)
        result.extend(range(start, start+length))
    return result


def triangles(vtx, mesh):
    groups, offset = unpack_from('<2i', vtx, mesh)
    for i in range(groups):
        block = mesh + offset + i*25
        count, vertices, length, indices, strips, table = unpack_from('<6i', vtx, block)
        remap = [unpack_from('<H', vtx, block + vertices + j*9 + 4)[0] for j in range(count)]
        ids = unpack_from(f'<{length}H', vtx, block+indices)
        for j in range(strips):
            size, start, flags = unpack_from('<ii10xB', vtx, block+table+j*27)
            strip = [remap[k] for k in ids[start:start+size]]
            if flags & 1:
                yield from strip
            else:
                for k in range(2, len(strip)):
                    yield from (strip[k-2+(k%2)], strip[k-1-(k%2)], strip[k])


def meshes(files, path, skin, material):
    mdl, vvd, vtx = (files[path[:-3]+suffix].read_bytes() for suffix in ('mdl', 'vvd', 'dx90.vtx'))
    if mdl[:4] != b'IDST' or vvd[:4] != b'IDSV' or integer(vtx, 0) != 7:
        raise ValueError(path)
    if not mdl[8:12] == vvd[8:12] == vtx[16:20]:
        raise ValueError('Mismatched model files ' + path)
    _, textures, _, roots, slots, skins, table, bodies, parts = unpack_from('<9i', mdl, 204)
    root = name(mdl, integer(mdl, roots))
    order = vertex_table(vvd)
    for b in range(bodies):
        body = parts + 16*b
        model = body + integer(mdl, body+12)
        count, offset, _, base = unpack_from('<4i', mdl, model+72)
        header = integer(vtx, 32) + 8*b
        detail = header + integer(vtx, header+4)
        lod = detail + integer(vtx, detail+4)
        if integer(vtx, lod) != count:
            raise ValueError('Mesh count mismatch')
        for i in range(count):
            slot, _, length, first = unpack_from('<4i', mdl, model+offset+i*116)
            index = unpack_from('<H', mdl, table + 2*((skin if 0 <= skin < skins else 0)*slots + slot))[0]
            text = textures + 64*index
            texture = material(root + name(mdl, text+integer(mdl, text)))
            faces = list(triangles(vtx, lod+integer(vtx, lod+4)+i*9))
            if not faces:
                continue
            if max(faces) >= length or len(faces)%3:
                raise ValueError('Invalid mesh indices ' + path)
            vertices = bytearray()
            for j in range(length):
                start = integer(vvd, 56) + order[base//48+first+j]*48 + 16
                vertices.extend(vvd[start:start+32])
            yield pack('<3i', texture, length, len(faces)) + vertices + pack(f'<{len(faces)}I', *faces)
