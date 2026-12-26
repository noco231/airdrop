from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
root = Path(__file__).resolve().parents[1]
dest = root / 'dist'
dest.mkdir(exist_ok=True)
with ZipFile(dest / 'AirDropConnect-source.zip','w',ZIP_DEFLATED) as z:
    for name in ['README.md','IPHONE.md','pubspec.yaml','pubspec.lock','setup.iss','logo.png','analysis_options.yaml','.metadata','.gitignore']:
        z.write(root/name,name)
    for name in ['lib','windows','android','ios','test','tools']:
        for folder, dirs, files in (root/name).walk():
            dirs[:] = [d for d in dirs if d not in {'ephemeral','.gradle','.kotlin','build','.cxx','__pycache__','Pods','.symlinks','xcuserdata','.swiftpm','DerivedData'}]
            for f in files:
                path=folder/f
                if f.startswith('GeneratedPluginRegistrant.') or f in {'Generated.xcconfig','flutter_export_environment.sh'}: continue
                if f in {'local.properties','key.properties'} or path.suffix in {'.iml','.jks','.p12'}: continue
                if name=='tools' and path.suffix in {'.kt','.xml'}: continue
                z.write(path,path.relative_to(root))
