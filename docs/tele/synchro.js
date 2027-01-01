// Synchro avec les autres appareils : la même salle chiffrée que l'appli. On ne crée et n'efface jamais rien : on fusionne.
var Y={salle:null,rev:0,base:null,occupe:false,encore:false,h:0,quand:0,faute:''};
async function salleAppli(code,sel){var t=new TextEncoder(),k=await crypto.subtle.importKey('raw',t.encode(propre(code)),'PBKDF2',false,['deriveBits']),b=new Uint8Array(await crypto.subtle.deriveBits({name:'PBKDF2',hash:'SHA-256',salt:t.encode('utopia|'+sel),iterations:80000},k,512));
  return{id:Array.from(b.slice(32)).map(function(x){return('0'+x.toString(16)).slice(-2)}).join(''),cle:await crypto.subtle.importKey('raw',b.slice(0,32),'AES-GCM',false,['encrypt','decrypt'])}}
async function passe(o,f){return new Uint8Array(await new Response(new Blob([o]).stream().pipeThrough(f)).arrayBuffer())}
async function ferme_(s,o){var iv=crypto.getRandomValues(new Uint8Array(12)),z=await passe(new TextEncoder().encode(JSON.stringify(o)),new CompressionStream('gzip')),c=new Uint8Array(await crypto.subtle.encrypt({name:'AES-GCM',iv:iv},s.cle,z)),t=new Uint8Array(12+c.length);t.set(iv);t.set(c,12);var r='';for(var i=0;i<t.length;i+=8192)r+=String.fromCharCode.apply(null,t.subarray(i,i+8192));return btoa(r)}
async function ouvre__(s,x){var t=Uint8Array.from(atob(x),function(c){return c.charCodeAt(0)}),z=new Uint8Array(await crypto.subtle.decrypt({name:'AES-GCM',iv:t.slice(0,12)},s.cle,t.slice(12)));return JSON.parse(new TextDecoder().decode(await passe(z,new DecompressionStream('gzip'))))}
async function litSalle(s,rev){var j=await rpc('utopia_lire',{p_id:s.id,p_rev:rev||0});return j?{rev:+j.rev||0,d:j.contenu?await ouvre__(s,j.contenu):null}:{rev:0,d:null}}
// Les profils déjà synchronisés avec cet abonnement (l'identifiant et le mot de passe ne partent jamais)
async function profils(){var h=new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(D.compte.n+'\u0000'+D.compte.p))),x=Array.from(h).map(function(b){return('0'+b.toString(16)).slice(-2)}).join(''),l=await litSalle(await salleAppli(x,'annuaire 1')),p=(l.d||{}).p||{};
  return Object.keys(p).map(function(c){return{code:c,n:String((p[c]||{}).n||'Profil'),d:(p[c]||{}).d||[],at:+(p[c]||{}).at||0}}).sort(function(a,b){return b.at-a.at})}
function unit(b,m,t){var B=new Set(b||[]),M=new Set(m),T=new Set(t);return[...M].filter(function(x){return T.has(x)||!B.has(x)}).concat([...T].filter(function(x){return!M.has(x)&&!B.has(x)}))}
function fusion(base,m,t){var n=function(o){return Object.keys(o||{}).length};
  // Tout disparu d'un coup d'un côté : ce n'est pas quelqu'un qui a tout retiré, on n'efface rien
  var bp=base&&base.p||{},bf=base&&base.f||[];if(n(bp)>=8&&(!n(m.p)||!n(t.p)))bp={};if(bf.length>=8&&(!m.f.length||!(t.f||[]).length))bf=[];
  var p={},tp=t.p||{};new Set(Object.keys(m.p).concat(Object.keys(tp))).forEach(function(k){var a=m.p[k],b=tp[k];if(a&&b)p[k]=(+a.at||0)>=(+b.at||0)?a:b;else{var u=a||b;if(!(k in bp)||(+u.at||0)>bp[k])p[k]=u}});
  var l=Object.keys(p);if(l.length>400){l.sort(function(a,b){return p[b].at-p[a].at});l.slice(400).forEach(function(k){delete p[k]})}
  var tc=t.c||[],bouge=JSON.stringify(m.c)!==JSON.stringify(base&&base.c||[]);
  return{p:p,f:unit(bf,m.f,t.f||[]),c:Array.from(new Set(bouge?m.c.concat(tc):tc.length?tc:m.c)).slice(0,30)}}
function trie(o){return Array.isArray(o)?o.map(trie):o&&typeof o==='object'?Object.keys(o).sort().reduce(function(r,k){r[k]=trie(o[k]);return r},{}):o}
function pareil(a,b){return JSON.stringify(trie(a))===JSON.stringify(trie(b))}
function mien(){return{p:JSON.parse(JSON.stringify(P)),f:F.slice(),c:R.slice()}}
async function synchro(){if(!PROFIL||!D.compte)return;if(Y.occupe){Y.encore=true;return}Y.occupe=true;var moi=PROFIL.code,change=false;
  try{if(Y.code!==moi){Y.salle=await salleAppli(moi,'synchro 2');Y.code=moi;Y.base=S.lis('base.'+moi,null)}
    for(var e=0;e<4;e++){var l=await litSalle(Y.salle);if(!PROFIL||PROFIL.code!==moi)return;
      // Salle effacée depuis un autre appareil : on garde tout ici et on arrête de suivre
      if(!l.rev||!l.d){Y.faute='Ce profil n\'est plus synchronisé.';return}
      var m=mien(),g=fusion(Y.base,m,l.d),app=S.lis('appareil',null);if(!app){app=Array.from(crypto.getRandomValues(new Uint32Array(8))).map(function(x){return LETTRES[x%LETTRES.length]}).join('');S.met('appareil',app)}
      var d=Object.assign({},l.d.d),vieux=!d[app]||Date.now()-d[app].at>36e5,rien=pareil(g,{p:l.d.p||{},f:l.d.f||[],c:l.d.c||[]});
      if(!rien||vieux){d[app]={n:'TV VIDAA',at:Date.now()};var j=await rpc('utopia_ecrire',{p_id:Y.salle.id,p_rev:l.rev,p_contenu:await ferme_(Y.salle,Object.assign({},l.d,g,{d:d})),p_court:false});if(!j||!j.ok)continue}
      if(!PROFIL||PROFIL.code!==moi)return;
      // Ce qui a bougé ici pendant l'échange est gardé
      var b0={p:{},f:m.f,c:m.c};for(var k in m.p)b0.p[k]=+m.p[k].at||0;var f=fusion(b0,mien(),g);change=!pareil(f,m);P=f.p;F=f.f;R=f.c;gardeBac();
      var b={p:{},f:g.f,c:g.c};for(k in g.p)b.p[k]=+g.p[k].at||0;Y.base=b;S.met('base.'+moi,b);Y.quand=Date.now();Y.faute='';break}
  }catch(x){Y.faute='Pas de réponse, ça réessaiera tout seul.'}
  finally{Y.occupe=false;if(Y.encore){Y.encore=false;synchroBientot()}}
  return change}
function synchroBientot(){clearTimeout(Y.h);Y.h=setTimeout(synchro,6000)}
