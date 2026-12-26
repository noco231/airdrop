import io, tarfile, gzip, pathlib, ast
base = pathlib.Path(__file__).resolve().parent
code = (base/'air.py').read_bytes()
ast.parse(code,feature_version=(3,7))
control = b"""Package: airdrop-connect
Version: 1.1-2
Architecture: all
Maintainer: AirDrop Connect <maintainer@airdrop-connect.invalid>
Section: net
Priority: optional
Depends: python3 (>= 3.7), python3-tk, openssl, xdg-utils, qrencode, iproute2
Description: Lightweight LAN file and text transfer client
"""
desktop = b"""[Desktop Entry]
Type=Application
Name=AirDrop Connect
Exec=airdrop-connect
Icon=folder-remote
Terminal=false
Categories=Network;FileTransfer;
"""

def archive(entries):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf,mode='w',format=tarfile.USTAR_FORMAT) as tar:
        for path, data, mode in entries:
            info = tarfile.TarInfo('./'+path)
            info.mode = mode
            info.size = len(data)
            tar.addfile(info,io.BytesIO(data))
    return gzip.compress(buf.getvalue(),mtime=0)

out = base.parent/'dist'/'airdrop-connect_1.1-2_all.deb'
out.parent.mkdir(exist_ok=True)
with out.open('wb') as f:
    f.write(b'!<arch>\n')
    for key, data in [('debian-binary',b'2.0\n'),
                      ('control.tar.gz',archive([('control',control,0o644)])),
                      ('data.tar.gz',archive([('usr/bin/airdrop-connect',code.replace(b'\r\n',b'\n'),0o755),
                         ('usr/share/applications/airdrop-connect.desktop',desktop,0o644)]))]:
        header = f'{key:<16}{0:<12}{0:<6}{0:<6}{"100644":<8}{len(data):<10}' .encode()+bytes([96,10])
        assert len(header)==60
        f.write(header+data+b'\n'*(len(data)%2))
print(out,out.stat().st_size)
