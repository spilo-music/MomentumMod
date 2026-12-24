from collections import defaultdict
from pathlib import Path
from struct import pack, pack_into, unpack_from
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'Tools'))
from PackAssets import asset_path, texture
from Models import static_props
from Physics import convexes


class AssetTest(unittest.TestCase):
    def image(self, fmt, frames=1, levels=1):
        header = bytearray(80)
        pack_into('<4sIIIHHIH',header,0,b'VTF',7,2,80,2,1,0,frames)
        pack_into('<iBiBB',header,52,fmt,levels,-1,0,0)
        return header

    def test_channels(self):
        image = self.image(12)+bytes([1,2,3,4,5,6,7,8])
        self.assertEqual(texture(image,True)[16:],bytes([3,2,1,4,7,6,5,8]))
        self.assertEqual(texture(image,False)[16:],bytes([3,2,1,255,7,6,5,255]))
        gray = self.image(6)+bytes([120,50,90,80])
        self.assertEqual(texture(gray,True)[16:],bytes([120,120,120,50,90,90,90,80]))

    def test_first_frame(self):
        image = self.image(3,2,2)+bytes(6)+bytes([9,8,7,6,5,4])+bytes(6)
        self.assertEqual(texture(image,False)[16:],bytes([7,8,9,255,4,5,6,255]))
        with self.assertRaises(ValueError):
            texture(image[:90],False)

    def test_physics(self):
        data = bytearray(268)
        pack_into('<i',data,8,1)
        pack_into('<i4s',data,16,len(data)-20,b'VPHY')
        pack_into('<i',data,80,48)
        data[92:96] = b'IVPS'
        pack_into('<ii',data,96,0,28)
        pack_into('<i',data,124,80)
        pack_into('<H',data,136,4)
        for i,face in enumerate(((0,1,2),(1,3,2),(0,3,1),(0,2,3))):
            pack_into('<HxxHxxH',data,144+16*i,*face)
        pack_into('<3f',data,204,.0254,-.0508,.0762)
        hull, = convexes(data)
        self.assertEqual(unpack_from('<I',hull)[0],4)
        for value,expected in zip(unpack_from('<3f',hull,4),(1,3,2)):
            self.assertAlmostEqual(value,expected,places=5)
        pack_into('<i',data,96,-28)
        with self.assertRaises(ValueError):
            list(convexes(data))

    def test_prop_table(self):
        table = pack('<i128sii',1,b'Models/Tree.mdl',0,1)
        pose = pack('<6f',1,2,3,0,90,0)
        groups = defaultdict(list)
        static_props(table+pose+bytes(8)+pack('<i',3)+bytes(32),groups)
        self.assertEqual(groups[('models/tree.mdl',3)],[pose])
        groups.clear()
        static_props(table+pose+bytes(44),groups,solid_only=True)
        self.assertFalse(groups)
        static_props(table+pose+bytes(6)+bytes([6])+bytes(37),groups,solid_only=True)
        self.assertEqual(groups[('models/tree.mdl',0)],[pose])
        self.assertEqual(asset_path('Models//Tree.mdl'),'models/tree.mdl')


if __name__ == '__main__':
    unittest.main()
