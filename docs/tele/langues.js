// Langues et sous-titres contenus dans la vidéo.
var LG={fr:'Français',fre:'Français',fra:'Français',en:'Anglais',eng:'Anglais',pt:'Portugais',por:'Portugais',es:'Espagnol',spa:'Espagnol',it:'Italien',ita:'Italien',de:'Allemand',ger:'Allemand',deu:'Allemand',ja:'Japonais',jpn:'Japonais',ko:'Coréen',kor:'Coréen',ar:'Arabe',ara:'Arabe',zh:'Chinois',chi:'Chinois',zho:'Chinois',ru:'Russe',rus:'Russe',nl:'Néerlandais',dut:'Néerlandais',nld:'Néerlandais',tr:'Turc',tur:'Turc',pl:'Polonais',pol:'Polonais'};
var QC=/qu[eé]b|\bvfq\b|\bvq\b|\bqc\b|canad|fr[-_ ]?ca\b|\(ca\)|\bvfc\b/i,FF=/\bvff\b|\bvfi\b|truefrench|france|\(fr\)|fr[-_ ]?fr\b|parisien|\bvf\b|international/i,FR=/fran[cç]ais|french|\bvf|\bvq/i;
function estFr(t){return/^fr/i.test(t.language||'')||FR.test(t.label||'')}
function sorte(t){if(!estFr(t))return'';var l=(t.language||'').toLowerCase().replace('_','-');return/^(fr|fre|fra)-ca/.test(l)||QC.test(t.label||'')?'qc':l==='fr-fr'||FF.test(t.label||'')?'fr':'?'}
// Deux pistes françaises dont une seule est reconnue : l'autre est forcément l'autre sorte
function sortes(l){var s=l.map(sorte),f=[];s.forEach(function(x,i){if(x)f.push(i)});if(f.length===2){var a=s[f[0]],b=s[f[1]];if(a!=='?'&&b==='?')s[f[1]]=a==='qc'?'fr':'qc';if(b!=='?'&&a==='?')s[f[0]]=b==='qc'?'fr':'qc'}return s}
function nomPiste(t,i,s,quoi){var c=(t.language||'').toLowerCase().split(/[-_]/)[0],n=s==='qc'?'Français (Québec)':s==='fr'?'Français (France)':LG[c]||(s?'Français':c&&c!=='und'?c.toUpperCase():''),l=String(t.label||'').trim();
  if(l&&l.toLowerCase()!==n.toLowerCase()&&!(s&&s!=='?'&&/^(vf[qfi]?|vq|truefrench|fran[cç]ais|french)$/i.test(l)))n=n?n+' · '+l:l;return n||quoi+' '+(i+1)}
function audios(){var a=L.v&&L.v.audioTracks;return a?Array.from({length:a.length},function(_,i){return a[i]}):[]}
function textes(){var t=L.v&&L.v.textTracks;return t?Array.from({length:t.length},function(_,i){return t[i]}).filter(function(x){return x.kind!=='metadata'&&x.kind!=='chapters'}):[]}
function choisitAudio(n){var a=audios();if(!a[n])return;a[n].enabled=true;a.forEach(function(t,i){if(i!==n)t.enabled=false})}
function choisitTexte(n){textes().forEach(function(t,i){t.mode=i===n?'showing':'disabled'});L.texte=n}
function memoireLangue(){var x=courant();return S.lis('langue.'+(x.serie||'tout'),null)||S.lis('langue.tout',null)||{a:'fr',t:null}}
function noteLangue(m){var x=courant();m=Object.assign({},memoireLangue(),m);S.met('langue.tout',m);if(x.serie)S.met('langue.'+x.serie,m)}
// Au démarrage : la langue choisie la dernière fois, sinon le français de France, puis les sous-titres qui vont avec
function regleLangues(){if(!L.on||L.direct)return;var a=audios(),t=textes(),sig=a.length+'|'+t.length;if(L.pistes===sig)return;L.pistes=sig;
  var m=memoireLangue(),s=sortes(a),prise=a.findIndex(function(x){return x.enabled});
  if(a.length>1){var v=-1;if(m.a==='qc')v=s.indexOf('qc');else if(m.a&&m.a!=='fr')v=a.findIndex(function(x){return(x.language||'').slice(0,2).toLowerCase()===m.a});
    if(v<0)v=s.indexOf('fr');if(v<0)v=s.indexOf('?');if(v<0)v=s.indexOf('qc');if(v>=0&&v!==prise){choisitAudio(v);prise=v}}
  if(t.length){var st=sortes(t),n=-1,force=function(x){return/forc/i.test(x.label||'')||x.kind==='forced'},francais=a.length?prise>=0&&!!s[prise]:true;
    if(m.t)n=t.findIndex(function(x){return(x.language||'').slice(0,2).toLowerCase()===m.t&&!force(x)});
    if(n<0&&m.t!=='non'&&!francais&&a[prise]&&a[prise].language)n=t.findIndex(function(x,i){return st[i]&&!force(x)});
    if(n<0)n=t.findIndex(function(x,i){return st[i]&&force(x)});choisitTexte(n)}}
function panneau(){var a=audios(),t=textes(),s=sortes(a),st=sortes(t),z=$('boite'),d=document.createElement('div');avant=cur;d.className='langues';z.innerHTML='';
  d.appendChild(el2('h3','Langue et sous-titres'));var c=el('cols');d.appendChild(c);
  function col(nom,l){var k=el('');k.appendChild(el('petit',nom));l.forEach(function(x){var b=el('opt f'+(x[1]?' oui':''),x[0]);b.onclick=function(){x[2]();panneau.garde=nom+x[0];fermeBoite();panneau()};b.dataset.z=nom+x[0];k.appendChild(b)});c.appendChild(k)}
  col('LANGUE',a.length?a.map(function(x,i){return[nomPiste(x,i,s[i],'Piste'),x.enabled,function(){choisitAudio(i);noteLangue({a:s[i]==='qc'?'qc':s[i]?'fr':(x.language||'').slice(0,2).toLowerCase()})}]}):[['Une seule langue visible par la TV',true,function(){}]]);
  col('SOUS-TITRES',[['Désactivés',!(L.texte>=0),function(){choisitTexte(-1);noteLangue({t:'non'})}]].concat(t.map(function(x,i){return[nomPiste(x,i,st[i],'Sous-titres'),L.texte===i,function(){choisitTexte(i);noteLangue({t:(x.language||'fr').slice(0,2).toLowerCase()})}]})));
  if(!t.length)c.lastChild.appendChild(el('gris','Aucun dans cette vidéo, ou la TV ne les montre pas.'));
  z.appendChild(d);z.hidden=false;var g=Array.from(d.querySelectorAll('.f')).find(function(x){return x.dataset.z===panneau.garde});vise(g||d.querySelector('.oui')||d.querySelector('.f'))}
// Compte rendu technique (jamais le titre, le compte ni l'adresse) : ce que la TV sait lire, pour réparer sans demander de photo
async function rapport(faute){try{if(!S.lis('rapport',1))return;var x=courant(),v=L.v,quoi=L.o.genre+'|'+(L.direct?'':x.e)+'|'+(faute||'ok'),f=S.lis('rapports',{}),j=new Date().toISOString().slice(0,10);if(f.j!==j)f={j:j,l:[]};if(f.l.length>=12||f.l.indexOf(quoi+audios().length+textes().length)>=0)return;f.l.push(quoi+audios().length+textes().length);S.met('rapports',f);
  var q={quoi:quoi,img:v.videoWidth+'x'+v.videoHeight,son:v.webkitAudioDecodedByteCount,api:[typeof v.audioTracks,typeof v.textTracks],a:audios().map(function(t){return[t.language,t.kind,sorte(t),t.enabled]}),t:textes().map(function(t){return[t.language,t.kind,sorte(t),t.mode,t.cues?t.cues.length:-1]}),perdu:v.getVideoPlaybackQuality?[v.getVideoPlaybackQuality().droppedVideoFrames,v.getVideoPlaybackQuality().totalVideoFrames]:0,mem:performance.memory?Math.round(performance.memory.usedJSHeapSize/1e6):0,gen:[x.tm?1:0,L.moments?L.moments.length:-1],ver:version,ua:navigator.userAgent};
  var id='d1a6'+Array.from(crypto.getRandomValues(new Uint8Array(30))).map(function(b){return('0'+b.toString(16)).slice(-2)}).join('');await rpc('utopia_ecrire',{p_id:id,p_rev:0,p_contenu:JSON.stringify(q),p_court:true})}catch(e){}}
