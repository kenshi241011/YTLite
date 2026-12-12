# Cambia UIDesignRequiresCompatibility a false en el Info.plist del IPA, para que iOS 26 dibuje Liquid Glass real.
import plistlib, sys, zipfile

src, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(src) as zin, zipfile.ZipFile(dst, 'w', zipfile.ZIP_DEFLATED, compresslevel=6) as zout:
    for item in zin.infolist():
        data = zin.read(item.filename)
        parts = item.filename.split('/')
        if len(parts) == 3 and parts[0] == 'Payload' and parts[1].endswith('.app') and parts[2] == 'Info.plist':
            info = plistlib.loads(data)
            print('Antes UIDesignRequiresCompatibility =', info.get('UIDesignRequiresCompatibility'))
            info['UIDesignRequiresCompatibility'] = False
            data = plistlib.dumps(info, fmt=plistlib.FMT_BINARY)
            print('Ahora UIDesignRequiresCompatibility = False')
        zout.writestr(item, data)
