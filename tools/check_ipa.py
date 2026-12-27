"""Checks an .ipa before it is published: that it is complete, built for iPhone and carries the data of this copy.
Usage: python -I tools/check_ipa.py path/ViceLink.ipa"""
import hashlib,os,plistlib,struct,sys,zipfile
sys.stdout.reconfigure(encoding='utf-8')
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); APP='Payload/ViceLink.app/'
ipa=zipfile.ZipFile(sys.argv[1]); names=set(ipa.namelist()); info=plistlib.loads(ipa.read(APP+'Info.plist'))
def sha(b): return hashlib.sha256(b).hexdigest()
def same(f):
    with open(os.path.join(ROOT,'app','Resources',f),'rb') as local: return APP+f in names and sha(ipa.read(APP+f))==sha(local.read())
checks={'complete':ipa.testzip() is None,
        'arm64':struct.unpack('<I',ipa.read(APP+'ViceLink')[4:8])[0]==0x100000c,
        'iPhone only':info.get('UIDeviceFamily')==[1],
        'maps inside':all(APP+f'tiles/leonida-{t}.pmtiles' in names for t in('day','night')),
        'English and Spanish':all(any(n.startswith(f'{APP}{l}.lproj/') for n in names) for l in('en','es')),
        'Lock Screen widget':any('PlugIns/ViceLinkWidgets.appex' in n for n in names),
        'unsigned':not any('_CodeSignature' in n or 'embedded.mobileprovision' in n for n in names)}
checks.update({f:same('data/'+f) for f in('guides.en.json','guides.es.json','places.en.json','places.es.json','licenses.txt')})
print(info['CFBundleDisplayName'],info['CFBundleShortVersionString'],'('+info['CFBundleVersion']+')','iOS',info['MinimumOSVersion'],info['CFBundleIdentifier'],info['DTSDKName'])
for k,ok in checks.items(): print('OK  ' if ok else 'FAIL',k)
with open(sys.argv[1],'rb') as f: print(sha(f.read()),os.path.getsize(sys.argv[1])//10**6,'MB')
sys.exit(not all(checks.values()))
