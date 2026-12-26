import air, runpy, ssl, sys, tempfile, threading, copy, types
from pathlib import Path
from unittest.mock import Mock

sender = types.ModuleType('sender')
exec(Path(air.__file__).read_bytes(), sender.__dict__)
with tempfile.TemporaryDirectory() as tmp:
    air.home = Path(tmp)
    air.folder = air.home/'in'
    air.folder.mkdir()
    sender.home = air.home/'sender'
    sender.home.mkdir()
    air.status = sender.status = Mock()
    air.root = Mock()
    air.confirm = sender.confirm = lambda *a: True
    sender.uid = '1'*64
    cert = Path(sys.base_prefix)/'Lib/test/certdata/keycert.pem'
    air.ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    air.ctx.load_cert_chain(str(cert))
    air.uid = air.sha(ssl.PEM_cert_to_DER_cert('-----BEGIN CERTIFICATE-----'+cert.read_text().split('-----BEGIN CERTIFICATE-----')[1].split('-----END CERTIFICATE-----')[0]+'-----END CERTIFICATE-----'))
    with air.Server(('127.0.0.1',0),air.Handler) as server:
        sender.PORT = server.server_port
        threading.Thread(target=server.serve_forever,daemon=True).start()
        scheme, address, pin = air.qr_payload('127.0.0.1').split(':')
        assert scheme == 'airconnect' and pin == air.uid
        c = sender.Client(address,pin)
        c.pair()
        c.pair()
        p = air.home/'file.txt'
        b = b'abc'*400000
        p.write_bytes(b)
        m = dict(name=p.name,size=len(b),sum=air.sha(b))
        c.post('/chunk',dict(m,offset=0),b[:30])
        assert c.post('/offset',m)['offset']==30
        for i in range(2):
            c.send(p,p.name)
        assert all((air.folder/n).read_bytes()==b for n in ('file.txt','file (1).txt'))
        c.post('/text',dict(sum=air.sha(b'hello')),b'hello')
        air.root.after.assert_called_once_with(0,air.show_text,'hello')
        try:
            c.post('/folder',dict(name='../escape'))
            raise AssertionError()
        except ValueError:
            pass
        c.conn.close()
        server.shutdown()
print('OK')
