#!/usr/bin/python3
import base64, hashlib, http.client, ipaddress, json, os, re, secrets
import socket, ssl, subprocess, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import tkinter as tk
from tkinter import ttk, filedialog, messagebox, simpledialog

PORT = 47832
home = Path.home() / '.airdrop-connect'
folder = Path.home() / 'AirDrop Connect'
name = socket.gethostname()[:80]
trust = {}
lock = threading.Lock()
asking = threading.Lock()
valid = re.compile('[a-f0-9]{64}').fullmatch
sha = lambda b: hashlib.sha256(b).hexdigest()


def check(ok):
    if not ok:
        raise ValueError('Проверьте данные и подключение')


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for b in iter(lambda: f.read(131072), b''):
            h.update(b)
    return h.hexdigest()


def save():
    tmp = home / 'devices.tmp'
    tmp.write_text(json.dumps(trust))
    tmp.replace(home / 'devices.json')


def remember(uid, token):
    check(valid(token))
    with lock:
        trust[uid] = token
        save()


def init():
    global uid, ctx
    os.umask(0o077)
    home.mkdir(exist_ok=True)
    folder.mkdir(exist_ok=True)
    if (home / 'devices.json').exists():
        trust.update(json.loads((home / 'devices.json').read_text()))
    cert, key = home / 'cert.pem', home / 'key.pem'
    if not cert.exists():
        subprocess.run(['openssl','req','-x509','-newkey','rsa:2048','-nodes',
                        '-days','3650','-subj','/CN=AirDrop Connect',
                        '-keyout',str(key),'-out',str(cert)], check=True)
    uid = sha(ssl.PEM_cert_to_DER_cert(cert.read_text()))
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(str(cert), str(key))


def receive(route, m, stream, length):
    if route == '/text':
        check(0 < length <= 4194304)
        b = stream.read(length)
        check(len(b) == length and sha(b) == m['sum'])
        root.after(0, show_text, b.decode())
        return {'ok': True}
    parts = m['name'].split('/')
    dest = folder
    for i, part in enumerate(parts):
        check(part and part == part.strip() and not part.endswith('.') and
              not part.startswith('.air-') and not re.search(r'[\x00-\x1f<>:"\\|?*\u202a-\u202e\u2066-\u2069]', part))
        dest = dest / part
        check(not dest.is_symlink())
        if route == '/folder' or i < len(parts)-1:
            dest.mkdir(exist_ok=True)
    if route == '/folder':
        return {'ok': True}
    size, total = m['size'], m['sum']
    check(type(size) is int and size >= 0 and valid(total))
    tag = sha((m['id'] + total + m['name']).encode())
    temp = folder / ('.air-' + tag + '.part')
    check(not temp.is_symlink())
    temp.touch(exist_ok=True)
    offset = temp.stat().st_size
    if route == '/cancel':
        temp.unlink()
    elif route == '/offset':
        return {'offset': offset}
    elif route == '/chunk':
        check(m['offset'] == offset and 0 < length <= size-offset)
        with temp.open('ab') as f:
            while length:
                b = stream.read(min(length, 131072))
                check(b)
                f.write(b)
                length -= len(b)
                offset += len(b)
        status.set('Приём {}%   {}'.format(offset*100//size, dest.name))
        return {'offset': offset}
    elif route == '/finish':
        check(offset == size)
        if digest(temp) != total:
            temp.unlink()
            raise ValueError()
        target, n = dest, 0
        while os.path.lexists(target):
            n += 1
            target = dest.with_name('{} ({}){}'.format(dest.stem,n,dest.suffix))
        temp.rename(target)
        status.set('Получено • ' + target.name)
    else:
        raise ValueError()
    return {'ok': True}


def confirm(ip, peer, label):
    if not asking.acquire(False):
        return False
    try:
        return messagebox.askyesno('Доверять устройству?',
            '{}  ({})\nСверьте оба кода\nДругой  {}\nВаш  {}\nРазрешить обмен без повторных запросов?'.format(
                label, ip, peer[:12].upper(), uid[:12].upper()), default='no')
    finally:
        asking.release()


class Handler(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def log_message(self, *args):
        pass

    def do_POST(self):
        try:
            m = json.loads(base64.urlsafe_b64decode(self.headers['x-air']))
            peer = m['id']
            check(valid(peer) and peer != uid)
            authorized = peer in trust and trust.get(peer) == m.get('token')
            length = int(self.headers.get('Content-Length', 0))
            check(not self.headers.get('Transfer-Encoding') and length >= 0)
            if self.path not in ('/chunk','/text'):
                check(length == 0)
            if self.path == '/hello':
                result = {'name': name}
            elif self.path == '/check':
                result = {'ok': authorized}
            elif self.path == '/pair':
                check(isinstance(m['name'],str) and len(m['name']) <= 80)
                check(confirm(self.client_address[0], peer, m['name']))
                token = secrets.token_hex(32)
                remember(peer, token)
                result = {'token': token}
            else:
                check(authorized)
                with lock:
                    result = receive(self.path,m,self.rfile,length)
        except Exception:
            self.close_connection = True
            result = {'error':'Передача отклонена или прервана'}
        body = json.dumps(result).encode()
        self.send_response(200)
        self.send_header('Content-Length',str(len(body)))
        self.end_headers()
        self.wfile.write(body)


class Server(ThreadingHTTPServer):
    def finish_request(self, sock, addr):
        sock.settimeout(45)
        with ctx.wrap_socket(sock, server_side=True) as tls:
            super().finish_request(tls, addr)


class Client:
    def __init__(self, ip, pin):
        self.ip = str(ipaddress.IPv4Address(ip))
        self.peer = pin
        self.conn = http.client.HTTPSConnection(self.ip, PORT, timeout=8,
            context=ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT))
        self.conn._context.check_hostname = False
        self.conn._context.verify_mode = ssl.CERT_NONE

    def post(self, path, data=None, body=b''):
        c = self.conn
        if c.sock is None:
            c.connect()
            actual = sha(c.sock.getpeercert(binary_form=True))
            check(actual != uid and (not self.peer or actual == self.peer))
            self.peer = actual
            c.sock.settimeout(600 if path == '/finish' else 125)
        m = dict(data or {}, id=uid, token=trust.get(self.peer))
        header = base64.urlsafe_b64encode(json.dumps(m).encode()).decode()
        c.request('POST',path,body,{'x-air':header})
        response = c.getresponse()
        result = json.loads(response.read(65536))
        if 'error' in result:
            raise ValueError(result['error'])
        return result

    def pair(self):
        label = self.post('/hello')['name']
        check(isinstance(label,str) and len(label)<=80)
        if self.peer in trust and self.post('/check').get('ok') is True:
            return
        if not confirm(self.ip,self.peer,label):
            raise ValueError('Отменено')
        self.conn.close()
        remember(self.peer,self.post('/pair',{'name':name})['token'])

    def send(self, path, rel):
        check(not path.is_symlink())
        if path.is_dir():
            self.post('/folder',{'name':rel})
            for item in path.iterdir():
                if not item.is_symlink():
                    self.send(item,rel+'/'+item.name)
            return
        check(path.is_file())
        status.set('Проверка • '+path.name)
        size = path.stat().st_size
        m = dict(name=rel,size=size,sum=digest(path))
        pos = self.post('/offset',m)['offset']
        check(0 <= pos <= size)
        with path.open('rb') as f:
            f.seek(pos)
            while pos < size:
                b = f.read(min(524288,size-pos))
                check(b)
                check(self.post('/chunk',dict(m,offset=pos),b)['offset']==pos+len(b))
                pos += len(b)
                status.set('Отправка {}%   {}'.format(pos*100//size,path.name))
        self.post('/finish',m)


def background(fn,*args):
    threading.Thread(target=fn,args=args,daemon=True).start()


def discover():
    peers = {}
    with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as s:
        s.setsockopt(socket.SOL_SOCKET,socket.SO_BROADCAST,1)
        try:
            s.bind(('',PORT))
        except OSError:
            status.set('Поиск недоступен. Введите IP')
            return
        packet = json.dumps(dict(air=1,name=name,id=uid)).encode()
        while True:
            try:
                s.sendto(packet,('255.255.255.255',PORT))
            except OSError:
                pass
            end = time.monotonic()+4
            while time.monotonic()<end:
                s.settimeout(max(.01,end-time.monotonic()))
                try:
                    b,(ip,_) = s.recvfrom(2048)
                    d = json.loads(b.decode())
                    if d['air']==1 and valid(d['id']) and d['id']!=uid and isinstance(d['name'],str) and len(d['name'])<=80:
                        peers[ip]=(d['name'],d['id'],time.monotonic())
                except socket.timeout:
                    break
                except (ValueError,TypeError,KeyError,OSError,RecursionError):
                    continue
            peers = {k:v for k,v in peers.items() if end-v[2]<18}
            devices.configure(values=[ip+'  '+v[0]+'  '+v[1][:12].upper() for ip,v in peers.items()])
            pins.update({ip+'  '+v[0]+'  '+v[1][:12].upper():v[1] for ip,v in peers.items()})


def show_text(value):
    win = tk.Toplevel(root)
    win.title('Получено')
    box = tk.Text(win,width=48,height=10,wrap='word')
    box.pack(fill='both',expand=True)
    box.insert('1.0',value)


def transfer(address, selection, message):
    client = None
    try:
        client = Client(address.split()[0],pins.get(address))
        status.set('Подключение…')
        client.pair()
        if message:
            b = message.encode()
            check(len(b)<=4194304)
            client.post('/text',dict(sum=sha(b)),b)
        for item in selection:
            client.send(Path(item),Path(item).name)
        status.set('Отправлено')
    except Exception as e:
        status.set(str(e) or 'Ошибка передачи')
    finally:
        if client:
            client.conn.close()
        for button in buttons:
            button.configure(state='normal')


def choose(kind):
    address = devices.get().strip()
    if not address:
        status.set('Выберите устройство или введите IP')
        return
    files, msg = [], None
    if kind == 'Файлы':
        files = filedialog.askopenfilenames()
    elif kind == 'Папка':
        path = filedialog.askdirectory()
        if path:
            files = [path]
    else:
        msg = simpledialog.askstring('Текст','Сообщение')
    if files or msg:
        for button in buttons:
            button.configure(state='disabled')
        background(transfer,address,files,msg)


def qr_payload(address):
    return 'airconnect:{}:{}'.format(ipaddress.IPv4Address(address), uid)


def show_qr():
    try:
        rows = subprocess.check_output(
            ['ip', '-o', '-4', 'addr', 'show', 'up'], text=True).splitlines()
        addresses = {}
        for row in rows:
            fields = row.split()
            ip = ipaddress.IPv4Interface(fields[3]).ip
            if not ip.is_loopback:
                addresses['{}   {}'.format(ip, fields[1])] = str(ip)
    except (OSError, subprocess.SubprocessError, IndexError, ValueError) as error:
        messagebox.showerror('Сетевые адреса', str(error))
        return
    if not addresses:
        messagebox.showinfo('Мой QR-код', 'Подключите ноутбук к сети телефона и снова откройте QR-код.')
        return
    win = tk.Toplevel(root)
    win.title('Мой QR-код')
    ttk.Label(win, text='На телефоне выберите «Сканировать QR-код»').pack(padx=12, pady=8)
    image = ttk.Label(win)
    image.pack()
    options = sorted(addresses, key=lambda a: not a.split()[1].startswith('wl'))
    choice = ttk.Combobox(win, values=options, state='readonly', width=32)
    choice.current(0)
    choice.pack(pady=8)
    ttk.Label(win, text='Код ноутбука  ' + uid[:12].upper()).pack(pady=(0, 10))

    def redraw(event=None):
        try:
            png = subprocess.check_output(['qrencode', '-t', 'PNG', '-s', '6',
                                           '-m', '4', '-o', '-', qr_payload(addresses[choice.get()])])
            image.photo = tk.PhotoImage(data=base64.b64encode(png).decode(), format='png')
            image.configure(image=image.photo)
        except (OSError, subprocess.SubprocessError, tk.TclError) as error:
            win.destroy()
            messagebox.showerror('Ошибка QR-кода', str(error))

    choice.bind('<<ComboboxSelected>>', redraw)
    redraw()


def forget():
    if messagebox.askyesno('Сброс','Забыть все доверенные устройства?'):
        def clear():
            with lock:
                trust.clear()
                save()
            status.set('Список очищен')
        background(clear)


if __name__ == '__main__':
    root = tk.Tk()
    root.title('AirDrop Connect')
    try:
        init()
        server = Server(('',PORT),Handler)
    except Exception as e:
        messagebox.showerror('Ошибка запуска',str(e))
        raise SystemExit(1)
    frame = ttk.Frame(root,padding=14)
    frame.pack(fill='both',expand=True)
    ttk.Label(frame,text=name+'    •    Ваш код  '+uid[:12].upper(),font=('Sans',11,'bold')).pack(anchor='w')
    ttk.Button(frame,text='Показать QR-код для телефона',command=show_qr).pack(fill='x',pady=(10,0))
    ttk.Label(frame,text='Получатель или IPv4').pack(anchor='w',pady=(14,3))
    pins = {}
    devices = ttk.Combobox(frame,width=44)
    devices.pack(fill='x')
    row = ttk.Frame(frame)
    row.pack(fill='x',pady=10)
    buttons = []
    for label in ('Файлы','Папка','Текст'):
        btn = ttk.Button(row,text=label,command=lambda k=label:choose(k))
        btn.pack(side='left',expand=True,fill='x')
        buttons.append(btn)
    status = tk.StringVar(value='Готов к приёму')
    ttk.Label(frame,textvariable=status,wraplength=360).pack(anchor='w')
    ttk.Separator(frame).pack(fill='x',pady=10)
    ttk.Button(frame,text='Открыть полученные',command=lambda:subprocess.Popen(['xdg-open',str(folder)])).pack(side='left')
    ttk.Button(frame,text='Сбросить доверие',command=forget).pack(side='right')
    background(server.serve_forever)
    background(discover)
    root.mainloop()
