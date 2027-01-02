import json,sys,time,urllib.parse,urllib.request
from playwright.sync_api import sync_playwright
import hashlib,gzip,base64,os,re as _re
from cryptography.hazmat.primitives.ciphers.aead import AESGCM
K={};REV={};GEN=[]
def propre(c): return _re.sub('[1IL]','J',_re.sub('[0O]','Q',_re.sub('[^A-Z0-9]','',c.upper())))
def salle(code,sel):
    k=hashlib.pbkdf2_hmac('sha256',propre(code).encode(),('utopia|'+sel).encode(),80000,64);return k[32:].hex(),k[:32]
def scelle(k,o): n=os.urandom(12);return base64.b64encode(n+AESGCM(k).encrypt(n,gzip.compress(json.dumps(o).encode()),None)).decode()
def descelle(k,t): t=base64.b64decode(t);return json.loads(gzip.decompress(AESGCM(k).decrypt(t[:12],t[12:],None)))
ann,ka=salle(hashlib.sha256(b'essai\0essai').hexdigest(),'annuaire 1');sy,ks=salle('ABCDE23456','synchro 2')
AT=int(time.time()*1000)
APP={'v':1,'p':{'movie:1':{'type':'movie','id':1,'ext':'mp4','title':'Essai film normal','image':'','pos':60,'dur':120,'done':False,'at':AT-1000},'movie:30':{'type':'movie','id':30,'pos':0,'dur':5000,'done':True,'at':AT-9000},'ep:1102':{'type':'episode','seriesId':1,'title':'Essai épisodes courts','image':'','poster':'','sub':'S1 · É2  Partie 2','epId':1102,'season':1,'ep':2,'pos':100,'dur':240,'done':False,'at':AT-500},'drive:abc':{'type':'drive','pos':50,'dur':500,'done':False,'at':AT-800}},'f':['movie:40','series:7','live:100005'],'t':{'movie:3':1},'l':[{'id':'z','name':'Ma soirée','keys':['movie:9']}],'c':[100002,100003],'w':{'TEL12345':{'2026':{'a':1}}},'d':{'TEL12345':{'n':'iPhone','at':AT}},'k':{}}
K[ann]=scelle(ka,{'p':{'ABCDE23456':{'n':'André','d':['iPhone'],'at':AT}}});K[sy]=scelle(ks,APP);REV={ann:3,sy:7}
def rpc(r):
    if r.request.method=='OPTIONS': return r.fulfill(status=200,headers={'access-control-allow-origin':'*','access-control-allow-headers':'*'})
    b=r.request.post_data_json;f=r.request.url.rsplit('/',1)[1]
    H={'access-control-allow-origin':'*','access-control-allow-headers':'*'}
    if f=='utopia_ecrire':
        i=b['p_id'];bon=REV.get(i,0)==b['p_rev']
        if bon: K[i]=b['p_contenu'];REV[i]=REV.get(i,0)+1
        o={'ok':bon,'rev':REV.get(i,0)}
    elif f=='utopia_lire': o={'contenu':K[b['p_id']],'rev':REV[b['p_id']]} if b['p_id'] in K else None
    elif f=='utopia_effacer': K.pop(b['p_id'],None);o=None
    elif f=='utopia-generique': GEN.append(b);o={'recap':[{'start_ms':2000,'end_ms':20000}],'intro':[{'start_ms':30000,'end_ms':60000}],'credits':[{'start_ms':200000,'end_ms':None}]}
    else:
        q={k:v for k,v in b.items() if k not in('serveur','nom','passe','action')};q.update(username=b['nom'],password=b['passe'])
        if b['action']: q['action']=b['action']
        d=urllib.request.urlopen(b['serveur']+'/player_api.php?'+urllib.parse.urlencode(q)).read()
        return r.fulfill(status=200,headers={**H,'content-type':'application/json'},body=d)
    r.fulfill(status=200,headers=H,body=json.dumps(o))
p=sync_playwright().start()
b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox','--enable-blink-features=AudioVideoTracks','--mute-audio','--autoplay-policy=no-user-gesture-required'])
c=b.new_context(viewport={'width':1280,'height':720});c.route('**/*supabase.co/**',rpc)
c.add_init_script("""window.HiUtils_createRequest=function(a,o){if(a=='fileRead')return{ret:true,msg:localStorage.getItem('tv')||'{"AppInfo":[{"Id":"x"}]}'};localStorage.setItem('tv',o.writedata);return{ret:true,msg:''}}""")
g=c.new_page();E=[]
g.on('pageerror',lambda e:E.append(str(e)));g.on('console',lambda m:E.append(m.text) if m.type=='error' and 'net::' not in m.text and '404' not in m.text else None)
n=[0]
def vue(t): n[0]+=1;g.screenshot(path=f'/tmp/essai/v{n[0]:02d}_{t}.png')
def k(*l,d=180):
    for x in l: g.keyboard.press(x);time.sleep(d/1000)
def ou(): return g.evaluate("cur&&(cur.dataset.z||cur.textContent)")
g.goto('http://127.0.0.1:8790/tele/');time.sleep(1.5);vue('lier')
code=g.evaluate("document.querySelector('.lie .c').textContent")
t=c.new_page();t.goto('http://127.0.0.1:8790/lier/#'+code);t.fill('#s','127.0.0.1:8099');t.fill('#n','essai');t.fill('#p','essai');t.click('#go');time.sleep(3);t.screenshot(path='/tmp/essai/v00_tel.png');t.close()
d=time.time();g.wait_for_selector('#page .une',timeout=60000);print('catalogue',round(time.time()-d,1),'s');time.sleep(1.5);vue('accueil')
E0=E
exec(open('/tmp/essai/suite.py').read())
print('ERREURS',E);b.close();p.stop()
