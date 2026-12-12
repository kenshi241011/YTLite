# Muestra datos del IPA: versión de SDK con la que se compiló YouTube y claves de Info.plist sobre Liquid Glass.
import plistlib, struct, sys, zipfile

ipa = zipfile.ZipFile(sys.argv[1])
app = next(n.split('/')[1] for n in ipa.namelist() if n.startswith('Payload/') and n.count('/') >= 2 and n.split('/')[1].endswith('.app'))
info = plistlib.loads(ipa.read(f'Payload/{app}/Info.plist'))
print('App:', app, info.get('CFBundleShortVersionString'))
print('UIDesignRequiresCompatibility:', info.get('UIDesignRequiresCompatibility'))
print('DTSDKName:', info.get('DTSDKName'), 'DTXcode:', info.get('DTXcode'), 'MinimumOSVersion:', info.get('MinimumOSVersion'))

data = ipa.read(f'Payload/{app}/{info["CFBundleExecutable"]}')
def ver(v): return f'{v >> 16}.{(v >> 8) & 0xff}.{v & 0xff}'
def scan(off):
    magic = struct.unpack_from('<I', data, off)[0]
    if magic != 0xfeedfacf: return
    ncmds = struct.unpack_from('<I', data, off + 16)[0]
    p = off + 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from('<II', data, p)
        if cmd == 0x32:  # LC_BUILD_VERSION
            platform, minos, sdk = struct.unpack_from('<III', data, p + 8)
            print('LC_BUILD_VERSION platform', platform, 'minos', ver(minos), 'sdk', ver(sdk))
        p += size
if struct.unpack_from('>I', data, 0)[0] == 0xcafebabe:
    n = struct.unpack_from('>I', data, 4)[0]
    for i in range(n): scan(struct.unpack_from('>IIIII', data, 8 + i * 20)[2])
else:
    scan(0)
