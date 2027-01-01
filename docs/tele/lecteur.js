// Lecteur : films, épisodes et chaînes, à la télécommande comme au pointeur.
var L={on:false};
function duree(s){s=Math.max(0,Math.floor(s||0));var h=Math.floor(s/3600),m=Math.floor(s/60)%60,x=s%60;return(h?h+':'+('0'+m).slice(-2):m)+':'+('0'+x).slice(-2)}
// o : {genre:'movie'|'series'|'live', liste:[…], i:0, debut:secondes}
function joue(o){
  ferme(true);var z=$('lecteur');z.innerHTML='<video playsinline></video><div class="rond"></div><div class="saut" hidden></div><div class="ui"><div><h3></h3><div class="gris"></div><div class="heure"></div></div><div><div class="barre f" data-z="barre"><b></b></div><div class="temps"><span></span><span></span></div><div class="bts"></div></div></div>';
  z.hidden=false;document.body.classList.add('film');L={on:true,o:o,v:z.querySelector('video'),essais:0,suite:0,ecrit:0,bouge:Date.now(),ici:-1,vers:-1};
  var v=L.v;v.onplaying=function(){L.essais=0;regleLangues();clearTimeout(L.rap);L.rap=setTimeout(function(){if(L.on)rapport()},7000);rond(false);peint()};v.onwaiting=function(){rond(true)};v.onpause=peint;v.onended=fin;
  v.onerror=function(){if(v.getAttribute('src'))casse('erreur '+(v.error?v.error.code:''))};
  v.onloadedmetadata=function(){if(!L.direct&&L.vise>0&&v.duration&&L.vise<v.duration-5)v.currentTime=L.vise;peint()};
  L.h=setInterval(bat,500);lance(o.debut||0);montre()}
function rond(x){var r=document.querySelector('#lecteur .rond');if(r)r.hidden=!x}
function courant(){return L.o.liste[L.o.i]}
function lance(pos){var x=courant(),v=L.v;clearTimeout(L.r);L.direct=L.o.genre==='live';L.vise=pos;L.ici=-1;L.pistes='';L.texte=-1;L.bouge=Date.now();L.change=Date.now();rond(true);
  document.querySelector('#lecteur h3').textContent=x.t;document.querySelector('#lecteur .ui .gris').textContent=x.st||'';document.querySelector('#lecteur .barre').style.visibility=document.querySelector('#lecteur .temps').style.visibility=L.direct?'hidden':'';
  v.pause();v.removeAttribute('src');v.load();boutons();
  // La connexion d'avant se ferme d'abord : certains abonnements n'en acceptent qu'une
  L.r=setTimeout(function(){if(!L.on)return;v.src=url(L.o.genre,x.id,L.direct?(L.essais%2?'ts':'m3u8'):x.e);v.load();var p=v.play();if(p&&p.catch)p.catch(function(e){if(e&&e.name==='NotAllowedError'){mot('Appuie sur OK pour lancer');rond(false)}})},L.deja?450:0);L.deja=1;
  if(L.direct){recente(x);guide(x)}}
function note(force){if(!L.on||L.direct)return;var v=L.v,x=courant();if(!(v.duration>60)||!isFinite(v.duration)||v.currentTime<5||L.ici<0)return;if(!force&&Date.now()-L.ecrit<10000)return;L.ecrit=Date.now();
  retiens(x,v.currentTime,v.duration)}
function bat(){if(!L.on)return;var v=L.v;
  if(v.currentTime!==L.ici){if(v.currentTime>0&&!v.seeking){L.ici=v.currentTime;L.bouge=Date.now()}note()}
  else if(v.paused&&L.ici>=0)L.bouge=Date.now();
  else if(Date.now()-L.bouge>(L.direct?12000:30000))casse('bloqué');
  if(!L.direct&&L.ici>0)regleLangues();if($('lecteur').classList.contains('vu')){temps();if(!v.paused&&Date.now()-L.vu>5000&&L.vers<0)cache()}
  if(!L.direct&&courant().serie&&v.duration>60&&v.duration-v.currentTime<(v.duration>1500?45:25)&&L.o.i+1<L.o.liste.length&&!L.dit){L.dit=1;montre();vise(document.querySelector('#lecteur [data-z=suivant]'))}}
function casse(m){var x=courant(),p=L.ici>0?L.ici:L.vise;L.bouge=Date.now();note(true);
  if(++L.essais<=2){rond(true);clearTimeout(L.r);L.r=setTimeout(function(){if(L.on)lance(p)},1500*L.essais);return}
  rapport(m);
  // Une chaîne coupée : on passe toute seule à la même chaîne dans une autre qualité
  if(L.direct){var deja=L.deja_=(L.deja_||[]).concat(x.k),s=secours(x).filter(function(y){return deja.indexOf(y.k)<0})[0];if(s){L.essais=0;L.o.liste=L.o.liste.slice();L.o.liste[L.o.i]=s;mot('Chaîne de secours : '+s.t);return lance(0)}}
  var b=[],autres=x.k[0]==='f'?versions(x).filter(function(y){return y.k!==x.k}):[];
  L.v.pause();L.v.removeAttribute('src');L.v.load();L.bouge=Infinity;rond(false);
  b.push(['Réessayer',function(){L.essais=0;L.deja_=[];lance(p)}]);if(autres[0])b.push(['Essayer une autre version',function(){L.essais=0;L.o.liste=autres.concat([x]);L.o.i=0;lance(p)}]);b.push(['Fermer',retour]);
  boite(L.direct?'Cette chaîne ne répond pas':'Cette vidéo ne se lit pas',(L.direct?'Elle est peut-être coupée en ce moment.':'Le fichier est peut-être trop lourd pour le navigateur de la TV, ou le serveur ne répond pas.')+' ('+m+')',b)}
function fin(){var x=courant();note(true);if(L.direct)return casse('coupé');
  // Un fichier coupé en route n'est pas une fin
  if(L.v.duration&&L.v.currentTime<L.v.duration-20)return casse('coupé');
  retiens(x,L.v.duration,L.v.duration,true);if(x.serie&&L.o.i+1<L.o.liste.length)return suivant(true);retour()}
function suivant(seul){if(L.o.i+1>=L.o.liste.length)return;if(!seul&&L.v.duration>0){if(L.v.currentTime/L.v.duration>.8)retiens(courant(),L.v.duration,L.v.duration,true);else note(true)}L.suite=seul?L.suite+1:0;L.dit=0;L.o.i++;L.essais=0;prepare(courant());
  if(L.suite>=4){L.suite=0;L.v.pause();L.bouge=Infinity;return boite('Tu regardes toujours ?',courant().t,[['Continuer',function(){lance(0)}],['Arrêter',retour]])}
  lance(0);montre()}
function zappe(d){var n=L.o.liste.length;L.o.i=(L.o.i+d+n)%n;L.essais=0;L.deja_=[];var x=courant();montre();document.querySelector('#lecteur h3').textContent=x.t;document.querySelector('#lecteur .ui .gris').textContent='';clearTimeout(L.z);L.v.pause();rond(true);L.bouge=Date.now();L.z=setTimeout(function(){if(L.on)lance(0)},500)}
async function guide(x){try{await new Promise(function(r){setTimeout(r,2500)});if(!L.on||courant()!==x)return;var g=await catalogue(D.compte,'get_short_epg',{stream_id:x.id,limit:2},0),l=liste(g&&g.epg_listings);if(!L.on||courant()!==x||!l.length)return;
  var t=function(e){return decodeURIComponent(escape(atob(e.title)))},h=function(e){var d=new Date(e.start_timestamp*1000);return d.getHours()+'h'+('0'+d.getMinutes()).slice(-2)};
  document.querySelector('#lecteur .ui .gris').textContent=t(l[0])+(l[1]?'   ·   '+h(l[1])+' '+t(l[1]):'')}catch(e){}}
// Avance : on empile les appuis, la vidéo ne bouge qu'une fois
function saute(s){if(L.direct||!L.v.duration)return;var base=L.vers>=0?L.vers:L.v.currentTime;L.vers=Math.max(0,Math.min(L.v.duration-3,base+s));montre();temps();var b=document.querySelector('#lecteur .saut');b.hidden=false;b.textContent=duree(L.vers);clearTimeout(L.t);L.t=setTimeout(va,650)}
function va(){if(!L.on||L.vers<0)return;L.v.currentTime=L.vers;L.vers=-1;L.ici=0;L.bouge=Date.now();document.querySelector('#lecteur .saut').hidden=true;if(!L.v.paused)rond(true)}
function temps(){var v=L.v,p=L.vers>=0?L.vers:v.currentTime,d=isFinite(v.duration)?v.duration:0,t=document.querySelectorAll('#lecteur .temps span');document.querySelector('#lecteur .barre b').style.width=(d?p/d*100:0)+'%';t[0].textContent=duree(p);t[1].textContent=d?'-'+duree(d-p):'';var n=new Date(),h=function(x){return x.getHours()+'h'+('0'+x.getMinutes()).slice(-2)};document.querySelector('#lecteur .heure').textContent=h(n)+(d&&!L.direct?'  ·  fin à '+h(new Date(Date.now()+(d-p)*1000)):'')}
function pause(){if(L.v.paused)L.v.play().catch(function(){});else{L.v.pause();note(true)}montre()}
function peint(){var b=document.querySelector('#lecteur [data-z=pause]');if(b){b.firstChild.innerHTML=icone_(L.v.paused?'lire':'pause');b.lastChild.textContent=L.v.paused?'Lecture':'Pause'}}
function boutons(){var z=document.querySelector('#lecteur .bts'),b=[['pause','pause','Pause',pause]];
  if(L.direct)b.push(['moins','moins','Chaîne précédente',function(){zappe(-1)}],['plus','plus_','Chaîne suivante',function(){zappe(1)}]);
  else{b.push(['recule','recule','Reculer de 10 s',function(){saute(-10)}],['avance','avance','Avancer de 10 s',function(){saute(10)}]);if(L.o.i+1<L.o.liste.length&&courant().serie)b.push(['suivant','suivant','Épisode suivant',function(){suivant()}])}
  b.push(['langues','langues','Langue et sous-titres',panneau],['taille','taille','Remplir l\'écran',function(){$('lecteur').classList.toggle('remplit');montre()}],['fermer','fermer','Fermer',retour]);
  z.innerHTML='';b.forEach(function(x){z.appendChild(rondB(x[1],x[2],x[3],x[0]))});peint()}
function montre(){if(!L.on)return;L.vu=Date.now();var z=$('lecteur');if(!z.classList.contains('vu')){z.classList.add('vu');vise(z.querySelector('[data-z=pause]'))}temps()}
function cache(){if(L.on&&$('boite').hidden)$('lecteur').classList.remove('vu')}
function ferme(muet){if(!L.on)return;note(true);clearInterval(L.h);clearTimeout(L.r);clearTimeout(L.t);clearTimeout(L.z);clearTimeout(L.rap);var v=L.v;L.on=false;v.onerror=v.onended=null;v.pause();v.removeAttribute('src');v.load();var z=$('lecteur');z.innerHTML='';z.className='';z.hidden=true;document.body.classList.remove('film');if(!muet){dessine();synchro().then(function(c){if(c&&!L.on&&$('boite').hidden&&pile.length&&/accueil|film|serie/.test(haute().v)){garde();dessine()}})}}
// Renvoie true si la touche est pour le lecteur
function toucheLecteur(k,rep){var vu=$('lecteur').classList.contains('vu');L.suite=0;L.vu=Date.now();
  if(k==='pause'){pause();return true}if(k==='avant'||k==='arriere'){saute(k==='avant'?30:-30);return true}
  if(k==='plus'||k==='moins'){if(L.direct)zappe(k==='plus'?1:-1);return true}
  if(!vu){if(k==='ok'){montre();return true}if(L.direct&&(k==='haut'||k==='bas')){zappe(k==='haut'?1:-1);return true}
    if(k==='gauche'||k==='droite'){if(L.direct)montre();else{saute((k==='droite'?1:-1)*(rep?30:10));vise(document.querySelector('#lecteur .barre'))}return true}montre();return true}
  if(cur&&cur.classList.contains('barre')){if(k==='gauche'||k==='droite'){saute((k==='droite'?1:-1)*(rep?30:10));return true}if(k==='ok'){if(L.vers>=0){clearTimeout(L.t);va()}else pause();return true}}
  return false}
