// Données : compte, catalogue (gardé sur la TV), reprises et favoris.
var D={compte:null,films:[],series:[],chaines:[],rf:[],rs:[],rc:[],quand:0};
var S={lis:function(k,d){try{var v=localStorage.getItem('utopia.'+k);return v?JSON.parse(v):d}catch(e){return d}},met:function(k,v){try{localStorage.setItem('utopia.'+k,JSON.stringify(v))}catch(e){}},ote:function(k){try{localStorage.removeItem('utopia.'+k)}catch(e){}}};
var base=null;
function ouvre(){return base||(base=new Promise(function(ok,non){var r=indexedDB.open('utopia',1);r.onupgradeneeded=function(){r.result.createObjectStore('k')};r.onsuccess=function(){ok(r.result)};r.onerror=function(){non(r.error)}}))}
async function dbLis(k){try{var b=await ouvre();return await new Promise(function(ok){var r=b.transaction('k').objectStore('k').get(k);r.onsuccess=function(){ok(r.result)};r.onerror=function(){ok(null)}})}catch(e){return null}}
async function dbMet(k,v){try{var b=await ouvre();await new Promise(function(ok){var t=b.transaction('k','readwrite');t.objectStore('k').put(v,k);t.oncomplete=t.onerror=t.onabort=ok})}catch(e){}}
function liste(x){return Array.isArray(x)?x:[]}
function image(v){if(Array.isArray(v))v=v.find(function(x){return typeof x==='string'&&/^http/.test(x)})||'';v=String(v||'').trim();return /^http/.test(v)?v:''}
// Les affiches de TMDB existent en petit : la TV n'a pas besoin de l'original
function petite(u,t){return u.replace(/(image\.tmdb\.org\/t\/p\/)[^/]+/,'$1'+(t||'w342'))}
var DEVANT=/^\s*(\|[^|]{1,8}\|\s*|\[[^\]]{1,10}\]\s*|(fr|en|es|de|it|pt|ar|tr|nl|pl|ru|uk|us|be|ca|ch|vf|vo|vff|vfq|vost|vostfr|multi|4k|hd|fhd|uhd|sd|nf|amz|dnp|nflx|top)\s*[-:|»]\s*)+/i;
var TECH='4k|uhd|fhd|hd|sd|hdr10\\+?|hdr|dv|dolby\\s+vision|multisub|multi|vff|vfq|vfi|vf|vostfr|vost|vo|truefrench|french|subfrench|1080p|720p|2160p|x264|x265|hevc|h264|webrip|bluray|remux|imax|3d|10bits?|atmos|fr';
var FIN=new RegExp('(?:\\b(?:'+TECH+')(?![a-z0-9]))[+\\s]*$','i'),PARE=new RegExp('[([{]\\s*(?:(?:'+TECH+'|19\\d\\d|20\\d\\d|en|pt|es|it|de)[\\s/+.,-]*)+[)\\]}]','ig');
function titre(n){var s=String(n||'').replace(DEVANT,'').replace(PARE,' ').trim();for(var i=0;i<8;i++){var c=s.replace(FIN,'').trim(),a=/^(.*\S)\s+(19|20)\d{2}$/.exec(c);if(a&&FIN.test(a[1]))c=a[1];if(c===s||!c)break;s=c}s=s.replace(/\s+/g,' ').replace(/[\s\-–|:]+$/,'').trim();return s||String(n||'').trim()}
function annee(n){var m=/\(((?:19|20)\d{2})\)/.exec(n)||/\S\s+((?:19\d\d|20[0-2]\d))\s*$/.exec(n);return m?m[1]:''}
function rayon(n){var s=String(n||'').replace(/^\W*(?:([A-Z]{2,3})\s*[|:\-–/\]]\s*)+/,'').replace(/\((multi|vf|vostfr|vost|fr|hd|fhd)\)|\b(multi|fhd|full ?hd|hevc|vod)\b|[|\[\]#*=★●•►◄▶✦_]+/ig,' ').replace(/\s+/g,' ').trim().replace(/^(les\s+)?(films?|s[eé]ries?|movies?|tv ?shows?)\b[\s\-–:|]*(?=\S)/i,'').trim();
  if(!s)return String(n||'').trim();var p=/^\W*([A-Z]{2,3})\s*[|:\-–\/\]]/.exec(n),pays=p&&!/^(FR|FRA|VF|VFF|VFQ|VOD|TV|HD|SD|UHD)$/.test(p[1])?' · '+p[1]:'';if(s===s.toUpperCase()&&s.length>3)s=s.toLowerCase().replace(/\b(tv|4k|3d|hd|uhd|hdr|imax|vostfr|vf|bbc|hbo|uk|tnt|nba|nfl|rmc|bein)\b/g,function(m){return m.toUpperCase()});return s[0].toUpperCase()+s.slice(1)+pays}
function chaine(n){var s=String(n||'').replace(/^\W*(?:[A-Z]{2,3}\s*[|:\-–/\]]\s*)+/,'').replace(/[|★●•►◄▶✦]+/g,' ').replace(/\s+/g,' ').trim();return s||String(n||'').trim()}
function simple(s){return String(s||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().replace(/[^a-z0-9]+/g,' ').trim()}
function film(x){return{k:'f'+x.stream_id,id:+x.stream_id,n:String(x.name||''),t:titre(x.name),a:annee(x.name||''),i:image(x.stream_icon),c:String(x.category_id),e:x.container_extension||'mp4',q:+x.added||0,r:+x.rating||0}}
function serie(x){return{k:'s'+x.series_id,id:+x.series_id,n:String(x.name||''),t:titre(x.name),a:String(x.year||x.releaseDate||x.release_date||'').slice(0,4),i:image(x.cover),c:String(x.category_id),q:+x.last_modified||0,r:+x.rating||0,f:image(x.backdrop_path),tm:+(x.tmdb||x.tmdb_id)||0,p:String(x.plot||'').slice(0,400)}}
function tele(x){return{k:'c'+x.stream_id,id:+x.stream_id,n:String(x.name||''),t:chaine(x.name),i:image(x.stream_icon),c:String(x.category_id)}}
function rayons(l){return liste(l).map(function(x){return{id:String(x.category_id),n:rayon(x.category_name)}})}
// Lit une énorme liste au fil de l'eau, objet par objet : la TV n'a jamais tout le fichier en mémoire
async function flux(action,fait,dit){
  var libre=derniere+1500-Date.now();if(libre>0)await new Promise(function(r){setTimeout(r,libre)});derniere=Date.now();
  var c=D.compte,coupe=new AbortController(),garde=setTimeout(function(){coupe.abort()},60000),r=[];
  try{
    var x=await fetch(BASE+'/functions/v1/utopia-catalogue',{method:'POST',headers:{'content-type':'application/json',apikey:CLE},body:JSON.stringify({serveur:c.s,nom:c.n,passe:c.p,action:action}),signal:coupe.signal});
    if(!x.ok)throw Error('le fournisseur refuse ('+x.status+')');
    var l=x.body.getReader(),dec=new TextDecoder(),t='',prof=0,chaine=false,ech=false,deb=-1,i=0,vus={},liste=false;
    for(;;){var m=await l.read();clearTimeout(garde);if(m.done)break;garde=setTimeout(function(){coupe.abort()},45000);t+=dec.decode(m.value,{stream:true});
      for(;i<t.length;i++){var k=t.charCodeAt(i);
        if(chaine){if(ech)ech=false;else if(k===92)ech=true;else if(k===34)chaine=false;continue}
        if(k===34)chaine=true;else if(k===91&&!prof)liste=true;else if(k===123){if(!prof++)deb=i}else if(k===125&&!--prof){try{var y=fait(JSON.parse(t.slice(deb,i+1)));if(y.id&&!vus[y.k]){vus[y.k]=1;r.push(y)}}catch(e){}deb=-1}}
      if(deb<0){t='';i=0}else if(deb>0){t=t.slice(deb);i-=deb;deb=0}
      dit(r.length)}
    derniere=Date.now();if(!liste||prof)throw Error('liste coupée');return r
  }finally{clearTimeout(garde)}}
// Tout le catalogue d'un genre ; si le fournisseur refuse la liste entière, rayon par rayon
async function tout(action,cats,fait,dit){
  for(var e=0;e<2;e++){try{var l=await flux(action,fait,function(n){dit(n.toLocaleString('fr-FR'))});if(l.length)return l;break}catch(x){derniere=Date.now()+4000}}
  var r=[],vu={},rate=0;for(var i=0;i<cats.length;i++){dit('rayon '+(i+1)+' sur '+cats.length);try{liste(await catalogue(D.compte,action,{category_id:cats[i].id},1)).forEach(function(x){var y=fait(x);if(!vu[y.k]){vu[y.k]=1;r.push(y)}})}catch(e){if(++rate>6)throw e}}
  return r}
async function charge(dit){
  var C=D.compte;dit('Chaînes…');var n={};
  n.rc=rayons(await catalogue(C,'get_live_categories'));n.chaines=await tout('get_live_streams',n.rc,tele,function(x){dit('Chaînes : '+x)});
  n.chaines=n.chaines.filter(function(x){return !/^[#=\-\s*]{2,}/.test(x.n)}).map(function(x,i){return[x,i]});var ou={};n.chaines.forEach(function(p){var c=cleChaine(p[0]);if(ou[c]==null)ou[c]=p[1]});n.chaines=n.chaines.sort(function(a,b){return ou[cleChaine(a[0])]-ou[cleChaine(b[0])]||rangQ(a[0].n)-rangQ(b[0].n)}).map(function(p){return p[0]});
  dit('Films…');n.rf=rayons(await catalogue(C,'get_vod_categories'));n.films=await tout('get_vod_streams',n.rf,film,function(x){dit('Films : '+x)});
  dit('Séries…');n.rs=rayons(await catalogue(C,'get_series_categories'));n.series=await tout('get_series',n.rs,serie,function(x){dit('Séries : '+x)});
  if(!n.films.length&&!n.chaines.length&&!n.series.length)throw Error('Le catalogue est vide');
  n.quand=Date.now();prend(n);await dbMet('catalogue',n)}
function prend(n){['films','series','chaines','rf','rs','rc','quand'].forEach(function(k){D[k]=n[k]||(k==='quand'?0:[])});
  D.par={};[D.films,D.series,D.chaines].forEach(function(l){l.forEach(function(x){D.par[x.k]=x})});
  function garde(r,l){var v={};l.forEach(function(x){v[x.c]=1});return r.filter(function(x){return v[x.id]})}D.rf=garde(D.rf,D.films);D.rs=garde(D.rs,D.series);D.rc=garde(D.rc,D.chaines);
  var non={};[['f',D.rf],['s',D.rs],['c',D.rc]].forEach(function(p){p[1].forEach(function(r){if(ADULTE.test(r.n))non[p[0]+r.id]=1})});
  D.ok=function(x){return !non[x.k[0]+x.c]};
  // Calculé une fois puis gardé avec le catalogue : refaire ça à chaque page coûtait cher à la TV
  D.films.forEach(function(x){if(!x.u)x.u=simple(x.t)+'|'+x.a});D.series.forEach(function(x){if(!x.u)x.u=simple(x.t)+x.a});D.chaines.forEach(function(x){if(!x.u)x.u=cleChaine(x)});
  var neuf=function(a,b){return b.q-a.q};D.films.sort(neuf);D.series.sort(neuf);D.memo={};
  // Un film en plusieurs qualités = une seule affiche, la version FHD devant (la TV refuse certains fichiers 4K)
  D.ver={};D.films.forEach(function(x){var c=x.u;(D.ver[c]=D.ver[c]||[]).push(x)});
  for(var c in D.ver)if(D.ver[c].length>1)D.ver[c].sort(function(a,b){return LOURD.test(a.n)-LOURD.test(b.n)})}
var ADULTE=/\bxxx\b|adult|\+ ?18|18 ?\+|porn/i,LOURD=/\b(4k|uhd|2160p?|dolby|dv|hdr)/i;
function versions(x){return D.ver[x.u]||[x]}
// Listes déjà préparées (vidées quand le catalogue change)
function memo(k,f){return D.memo[k]||(D.memo[k]=f())}
function duRayon(g,id){return(memo('par'+g,function(){var r={};(g==='f'?D.films:g==='s'?D.series:D.chaines).forEach(function(x){(r[x.c]=r[x.c]||[]).push(x)});return r})[id]||[])}
// Une seule affiche par titre
function uniques(l,max){var v={},r=[];for(var i=0;i<l.length&&!(max&&r.length>=max);i++){var x=l[i],c=x.u;if(!v[c]){v[c]=1;r.push(x)}}return r}
function url(genre,id,ext){var c=D.compte;return c.s+'/'+genre+'/'+encodeURIComponent(c.n)+'/'+encodeURIComponent(c.p)+'/'+id+'.'+ext}
// Reprises, liste et chaînes récentes : même forme que dans l'appli, pour que la synchro marche dans les deux sens.
// P : 'movie:12' ou 'ep:34' -> {type,pos,dur,done,at,…}   F : ['movie:12','series:5','live:9']   R : [numéros de chaînes]
var P={},F=[],R=[],PROFIL=null;
function cle(x){return({f:'movie:',s:'series:',c:'live:',e:'ep:'})[x.k[0]]+x.id}
function parCle(c){var i=c.indexOf(':'),g=({movie:'f',series:'s',live:'c'})[c.slice(0,i)];return g?D.par[g+c.slice(i+1)]:null}
function bac(){return PROFIL?PROFIL.code:'ici'}
function ouvreBac(){var b=S.lis('bac.'+bac(),null)||{};P=b.p||{};F=b.f||[];R=b.r||[]}
function gardeBac(){var l=Object.keys(P);if(l.length>400)l.sort(function(a,b){return P[a].at-P[b].at}).slice(0,l.length-400).forEach(function(x){delete P[x]});S.met('bac.'+bac(),{p:P,f:F,r:R})}
function fiche0(x){if(x.k[0]==='f')return{type:'movie',id:x.id,ext:x.e,title:x.n,image:x.i};var s=D.par[x.serie]||{};
  return{type:'episode',seriesId:s.id||0,title:s.n||x.t,image:s.f||s.i||'',poster:s.i||'',sub:'S'+x.s+' · É'+x.ep+'  '+nomEp(x).replace(/^\d+\. /,''),epId:x.id,season:x.s,ep:x.ep}}
function retiens(x,pos,dur,fini){var ep=x.k[0]==='e';if(!(dur>=60))return;if(!fini&&pos/dur>(ep&&dur<1200?.8:.94))fini=true;if(!fini&&pos<=20)return;
  P[cle(x)]=Object.assign({},P[cle(x)],fiche0(x),{pos:fini?0:Math.floor(pos),dur:Math.floor(dur),done:!!fini,at:Date.now()});gardeBac()}
// Épisode fini : le suivant prend sa place dans « Continuer à regarder »
function prepare(x){var v=P[cle(x)];if(v&&v.done)return;P[cle(x)]=Object.assign({},v,fiche0(x),{pos:Math.max(1,v&&+v.pos||0),dur:v&&+v.dur||(x.d>60?x.d:2700),done:false,at:Date.now()+1});gardeBac()}
function pos(x){var v=P[cle(x)];return v&&!v.done?+v.pos||0:0}
function part(x){var v=P[cle(x)];return v&&!v.done&&v.dur?v.pos/v.dur:0}function fini(x){var v=P[cle(x)];return!!(v&&v.done)}
function marque(x,vu){if(vu)P[cle(x)]=Object.assign({},P[cle(x)],fiche0(x),{pos:0,done:true,at:Date.now()});else delete P[cle(x)];gardeBac();synchroBientot()}
function aime(x){var c=cle(x),i=F.indexOf(c);if(i<0)F.unshift(c);else F.splice(i,1);gardeBac();synchroBientot();return i<0}
function recente(x){var i=R.indexOf(x.id);if(i>=0)R.splice(i,1);R.unshift(x.id);R=R.slice(0,20);gardeBac()}
// Le dernier épisode commencé de chaque série, et les films en cours
function enCoursTout(){var vu={},r=[];Object.keys(P).filter(function(k){var v=P[k];return v&&!v.done&&v.pos>0}).sort(function(a,b){return P[b].at-P[a].at}).forEach(function(k){var v=P[k],x=v.type==='episode'?D.par['s'+v.seriesId]:v.type==='movie'?D.par['f'+(v.id||k.split(':')[1])]:null;if(x&&!vu[x.k]){vu[x.k]=1;r.push({x:x,v:v,k:k})}});return r}
function dernierEp(x){var m=null;for(var k in P){var v=P[k];if(v&&v.type==='episode'&&+v.seriesId===x.id&&(!m||v.at>m.at))m=Object.assign({cle:k},v)}return m}
// Chaînes : une ligne par chaîne, la FHD devant, les autres qualités en secours
function sansQualite(t){return simple(String(t).replace(/\b(4k|uhd|fhd|full ?hd|hd|sd|hevc|h265|raw|1080p?|720p?|50 ?fps)\b/ig,' '))}
function rangQ(n){return/\bfhd|1080/i.test(n)?0:/\bhd\b|720/i.test(n)?1:/4k|uhd/i.test(n)?3:/\bsd\b/i.test(n)?4:2}
function pays(n){var m=/^\W*([A-Z]{2,3})\s*[|:\-–\/\]]/.exec(n);return m?m[1]:''}
function cleChaine(x){return pays(x.n)+'|'+(sansQualite(x.t)||x.k)}
function secours(x){return D.chaines.filter(function(y){return y.k!==x.k&&y.u===x.u}).sort(function(a,b){return rangQ(a.n)-rangQ(b.n)})}
