// UTOPIA sur la TV : navigation, pages et connexion.
function $(i){return document.getElementById(i)}
function el(c,t){var e=document.createElement('div');e.className=c;if(t!=null)e.textContent=t;return e}
function bouton(t,f,c,z){var b=el('b f '+(c||''),t);b.onclick=f;b.dataset.z=z||t;return b}
function mot(t){var m=$('mot');m.textContent=t;m.hidden=false;clearTimeout(mot.h);mot.h=setTimeout(function(){m.hidden=true},3500)}
// Dessins des boutons ronds (le nom se déplie quand on est dessus)
var DS={lire:'<path d="M8 5v14l11-7z" fill="currentColor"/>',pause:'<path d="M7 5h3v14H7zM14 5h3v14h-3z" fill="currentColor" stroke="none"/>',recule:'<path d="M4 5v5h5"/><path d="M5 10a8 8 0 1 1-1 5"/>',avance:'<path d="M20 5v5h-5"/><path d="M19 10a8 8 0 1 0 1 5"/>',suivant:'<path d="M5 5v14l10-7z" fill="currentColor"/><path d="M19 5v14"/>',avantE:'<path d="M19 5v14L9 12z" fill="currentColor"/><path d="M5 5v14"/>',episodes:'<path d="M4 6h16M4 12h16M4 18h10"/>',langues:'<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M7 11h4M14 11h3M7 15h7"/>',taille:'<path d="M4 9V5h4M20 9V5h-4M4 15v4h4M20 15v4h-4"/>',fermer:'<path d="m6 6 12 12M18 6 6 18"/>',ajoute:'<path d="M12 5v14M5 12h14"/>',ok:'<path d="m5 13 4 4L19 7"/>',debut:'<path d="M4 5v5h5"/><path d="M5 10a8 8 0 1 1-1 5"/>',vu:'<circle cx="12" cy="12" r="9"/><path d="m8 12 3 3 5-6"/>',moins_:'<circle cx="12" cy="12" r="9"/><path d="M8 12h8"/>',versions:'<path d="m12 4 9 5-9 5-9-5z"/><path d="m3 14 9 5 9-5"/>',infos:'<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8v.1"/>',moins:'<path d="m6 15 6-6 6 6"/>',plus_:'<path d="m6 9 6 6 6-6"/>'};
function icone_(n){return'<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'+DS[n]+'</svg>'}
function rondB(i,t,f,z){var b=el('r f'),d=el('ic'),n=el('no',t);d.innerHTML=icone_(i);b.appendChild(d);b.appendChild(n);b.onclick=f;b.dataset.z=z||t;return b}
function grand(t,f,z){var b=bouton('',f,'plein lire',z);b.innerHTML=icone_('lire');b.appendChild(document.createTextNode(t));return b}
var avant=null;
function boite(t,p,b){var z=$('boite'),d=document.createElement('div');if(z.hidden)avant=cur;d.innerHTML='<h3></h3><p></p><div class="bts"></div>';d.firstChild.textContent=t;d.children[1].textContent=p;if(!p)d.children[1].hidden=true;z.innerHTML='';z.appendChild(d);b.forEach(function(x){d.lastChild.appendChild(bouton(x[0],function(){fermeBoite();x[1]&&x[1]()}))});z.hidden=false;vise(d.querySelector('.f'))}
function fermeBoite(){$('boite').hidden=true;$('boite').innerHTML='';if(avant&&avant.isConnected)vise(avant)}

// ---- Curseur ----
var cur=null;
function vise(e,doux){if(!e||e===cur&&e.classList.contains('la'))return;if(cur)cur.classList.remove('la');cur=e;e.classList.add('la');var m=$('menu').contains(e);if(vise.menu!==m){vise.menu=m;$('menu').classList.toggle('ouvert',m)}if($('boite').contains(e))e.scrollIntoView({block:'nearest'});else if(!vise.souris)centre(e,doux)}
var Y0=0;
function defY(y,d){var f=$('fil');y=Math.round(Math.max(0,Math.min(y,f.offsetHeight-innerHeight)));if(y===Y0&&f.dataset.p)return;Y0=y;f.dataset.p=1;f.style.transition=d?'transform .18s ease-out':'none';f.style.transform='translate3d(0,'+-y+'px,0)';var c=f.querySelector('.rech>div');if(c){c.style.transition=f.style.transition;c.style.transform='translate3d(0,'+y+'px,0)'}suite()}
function defX(r,x,d){x=Math.round(Math.max(0,Math.min(x,r.scrollWidth-r.parentNode.clientWidth)));if(x===(r.x||0))return;r.x=x;r.style.transition=d?'transform .18s ease-out':'none';r.style.transform='translate3d('+-x+'px,0,0)'}
function hautDe(e){var y=0,f=$('fil');while(e&&e!==f){y+=e.offsetTop;e=e.offsetParent}return y}
function centre(e,doux){var f=$('fil');if(!f.contains(e))return;var r=e.closest('.rang,.bulles');if(r){var x=e.offsetLeft-f.offsetWidth*.3;defX(r,x<e.offsetWidth*.5?0:x,doux)}
  var y=hautDe(e),v=innerHeight;defY(e.closest('.une,.bulles,.haute')&&y<v*.9?0:y-(v-e.offsetHeight)/2,doux);images(e)}
// Affiches : seulement celles de l'écran et juste à côté
function mets(i){if(i&&i.dataset.s){i.src=i.dataset.s;delete i.dataset.s}}
function plage(l,a,b){for(var i=Math.max(0,a);i<b&&i<l.length;i++)mets(l[i].querySelector('img[data-s]'))}
function images(e){var g=e&&e.closest('.grille');if(g&&!e.closest('.rech')){var i=Array.prototype.indexOf.call(g.children,e),n=colonnes(g);return plage(g.children,i-n*3,i+n*4)}
  var l=lignes(),c=e&&l.indexOf(ligne(e));if(!(c>=0))c=0;for(var k=Math.max(0,c-1);k<=c+3&&k<l.length;k++){var z=l[k];if(z.classList.contains('grille')){plage(z.children,0,24);continue}if(!z.classList.contains('rang')){Array.from(z.querySelectorAll('img[data-s]')).slice(0,8).forEach(mets);continue}
    var p=Math.floor((z.x||0)/((z.children[0]||{}).offsetWidth||200));plage(z.children,p-1,p+9)}}
function colonnes(g){if(!g.cols){var c=g.children,n=1;while(n<c.length&&c[n].offsetTop===c[0].offsetTop)n++;if(c.length<=n)return n;g.cols=n}return g.cols}
function lignes(){return Array.from($('fil').querySelectorAll('.rang,.bulles,.bts,.grille,.ep,.clavier'))}
function ligne(e){return e.closest('.rang,.bulles,.bts,.grille,.clavier,.ep')}
function zone(){if(!$('boite').hidden)return[$('boite')];if(L.on)return[$('lecteur')];return[$('page'),$('menu')]}
function versMenu(){if(document.body.classList.contains('seul'))return;memoire=cur;vise($('menu').querySelector('.ici')||$('menu').querySelector('.f'))}
// Dans les pages : on connaît la rangée, pas besoin de tout mesurer
function bougePage(d,rep){var g=ligne(cur),s=d==='gauche'||d==='haut'?-1:1,hor=d==='gauche'||d==='droite',n=null,gr=g&&g.classList.contains('grille');if(!g)return false;
  if(hor){n=s>0?cur.nextElementSibling:cur.previousElementSibling;if(n&&!n.classList.contains('f'))n=null;if(n&&gr&&n.offsetTop!==cur.offsetTop)n=null;if(n)vise(n,!rep);else if(s<0)versMenu();return true}
  if(gr){var i=Array.prototype.indexOf.call(g.children,cur),c=colonnes(g),j=i+s*c;if(j>=g.children.length&&Math.floor(i/c)<Math.floor((g.children.length-1)/c))j=g.children.length-1;n=g.children[j];if(n){vise(n,!rep);return true}}
  var l=lignes(),k=l.indexOf(g)+s;while(l[k]&&!(l[k].classList.contains('f')||l[k].querySelector('.f')))k+=s;var z=l[k];if(!z){if(s<0)defY(0,true);return true}
  if(z.classList.contains('f')){vise(z,!rep);return true}
  // L'affiche la plus proche à l'écran, sans mesurer l'écran ; les bulles gardent celle qui est choisie
  var x=cur.offsetLeft+cur.offsetWidth/2-(g.x||0),m=1e9,e=z.classList.contains('bulles')?z.querySelector('.ici'):null;if(!e)(z.classList.contains('grille')?Array.from(z.children).slice(0,colonnes(z)):Array.from(z.querySelectorAll('.f'))).forEach(function(y){var q=Math.abs(y.offsetLeft+y.offsetWidth/2-(z.x||0)-x);if(q<m){m=q;e=y}});
  vise(e,!rep);return true}
function bouge(d,rep){var z=zone();if(!cur||!cur.isConnected||!z.some(function(x){return x.contains(cur)}))return vise(z[0].querySelector('.f')||z[z.length-1].querySelector('.f'));
  var m=$('menu'),dm=m.contains(cur);
  if(dm&&d==='droite')return vise(memoire&&memoire.isConnected?memoire:$('fil').querySelector('.f'));
  if(!dm&&z[0]===$('page')&&!cur.closest('.rech')&&bougePage(d,rep))return;
  // Menu, boîtes, lecteur, recherche : peu d'éléments, on mesure
  var l=Array.from((dm?m:z[0]).querySelectorAll('.f')),a=cur.getBoundingClientRect(),ax=(a.left+a.right)/2,ay=(a.top+a.bottom)/2,hor=d==='gauche'||d==='droite',s=d==='gauche'||d==='haut'?-1:1,mieux=null,note=1e9;
  l.forEach(function(e){if(e===cur)return;var r=e.getBoundingClientRect();if(!r.width)return;var x=(r.left+r.right)/2,y=(r.top+r.bottom)/2,n;
    if(hor){if((x-ax)*s<=2||Math.max(r.top,a.top)>=Math.min(r.bottom,a.bottom))return;n=Math.abs(x-ax)+Math.abs(y-ay)*2}
    else{if((y-ay)*s<=2||(s>0?r.top<a.bottom-a.height*.5:r.bottom>a.top+a.height*.5))return;n=Math.abs(s>0?r.top-a.bottom:a.top-r.bottom)*20+Math.max(0,Math.max(r.left,a.left)-Math.min(r.right,a.right))*2+Math.abs(x-ax)*.5}
    if(n<note){note=n;mieux=e}});
  if(mieux)vise(mieux,!rep);else if(d==='gauche'&&z[0]===$('page')&&!dm)versMenu()}
// Touche maintenue : on attend que l'écran ait suivi avant le pas d'après, sinon les pas s'empilent
var libre=true,N={n:0,t:0,m:0,p:{}};
function pas(d,rep){if(rep&&!libre)return;libre=false;var t=performance.now();bouge(d,rep);requestAnimationFrame(function(){requestAnimationFrame(function(){libre=true;var x=performance.now()-t;N.n++;N.t+=x;if(x>N.m)N.m=x;if(N.n===40)rapportNav()})})}
function rapportNav(){if(!S.lis('rapport',1))return;var g='';try{var c=document.createElement('canvas').getContext('webgl'),e=c.getExtension('WEBGL_debug_renderer_info');g=c.getParameter(e?e.UNMASKED_RENDERER_WEBGL:c.RENDERER)}catch(x){g='aucun'}
  var q={quoi:'menus',moy:Math.round(N.t/N.n),pire:Math.round(N.m),pages:N.p,ecran:[innerWidth,innerHeight,devicePixelRatio],coeurs:navigator.hardwareConcurrency,memoire:navigator.deviceMemory,puce:g,elements:document.querySelectorAll('*').length,films:D.films.length,series:D.series.length,
    episodesDansFilms:D.films.filter(function(x){return/S\d{1,2}\s?E\d{1,3}/i.test(x.n)}).length,rayonsSeriesDansFilms:D.rf.filter(function(x){return/s[eé]rie|saison/i.test(x.n)}).length,ver:version};
  var id='d1a6'+Array.from(crypto.getRandomValues(new Uint8Array(30))).map(function(b){return('0'+b.toString(16)).slice(-2)}).join('');rpc('utopia_ecrire',{p_id:id,p_rev:0,p_contenu:JSON.stringify(q),p_court:true}).catch(function(){})}
var memoire=null;
var TOUCHES={37:'gauche',38:'haut',39:'droite',40:'bas',13:'ok',8:'retour',27:'retour',461:'retour',10009:'retour',415:'pause',19:'pause',179:'pause',463:'pause',503:'pause',417:'avant',412:'arriere',427:'plus',428:'moins',33:'plus',34:'moins',413:'retour'};
addEventListener('keydown',function(e){var k=TOUCHES[e.keyCode];souris(false);
  if(!k){if(e.key&&e.key.length===1&&!e.ctrlKey&&!e.metaKey){if(pile.length&&haute().v==='recherche'&&!L.on&&$('boite').hidden){e.preventDefault();tape(e.key)}else if(e.keyCode===70)e.preventDefault();else if(e.key===' '&&L.on)pause()}return}
  if(e.keyCode===8&&!L.on&&$('boite').hidden&&pile.length&&haute().v==='recherche'&&haute().q){e.preventDefault();return tape(null)}
  e.preventDefault();e.stopPropagation();
  if(k==='retour')return retour();
  if(L.on&&$('boite').hidden&&toucheLecteur(k,e.repeat))return;
  if(k==='ok'){if(!e.repeat&&cur&&cur.isConnected)cur.click();return}
  if(k==='plus'||k==='moins'){for(var i=0;i<3;i++)bouge(k==='plus'?'haut':'bas',true);return}
  if(k==='gauche'||k==='haut'||k==='droite'||k==='bas')pas(k,e.repeat)},true);
// Pointeur : certaines télécommandes VIDAA déplacent une flèche au lieu du curseur
function souris(x){if(vise.souris===x)return;vise.souris=x;document.body.classList.toggle('souris',x)}
var mx=-1,my=-1;addEventListener('mousemove',function(e){if(e.clientX===mx&&e.clientY===my)return;var un=mx<0;mx=e.clientX;my=e.clientY;if(un)return;souris(true);if(L.on&&$('boite').hidden)montre();var f=e.target.closest&&e.target.closest('.f');if(f)vise(f)});
$('haut').onclick=function(){defY(Y0-innerHeight*.75,true);tard()};$('bas').onclick=function(){defY(Y0+innerHeight*.75,true);tard()};
addEventListener('wheel',function(e){if(L.on||!$('boite').hidden)return;defY(Y0+(e.deltaY>0?1:-1)*innerHeight*.35,true);tard()},{passive:true});
// Au pointeur, on charge les affiches qui arrivent à l'écran
function tard(){clearTimeout(tard.h);tard.h=setTimeout(function(){$('fil').querySelectorAll('img[data-s]').forEach(function(i){var r=i.parentNode.getBoundingClientRect();if(r.bottom>-200&&r.top<innerHeight+300&&r.right>0&&r.left<innerWidth+200)mets(i)})},220)}
$('lecteur').addEventListener('click',function(e){var b=e.target.closest('.barre');if(b&&!L.direct&&L.v.duration&&e.clientX){var r=b.getBoundingClientRect();L.vers=(e.clientX-r.left)/r.width*L.v.duration;va();montre()}else if(!e.target.closest('.f')&&vise.souris)pause()});

// ---- Pages : une pile, chaque page se redessine et retrouve sa place ----
var pile=[];function haute(){return pile[pile.length-1]}
var dernier=0;
function retour(){var t=Date.now();if(t-dernier<350)return;dernier=t;
  if(!$('boite').hidden){fermeBoite();if(L.on&&L.bouge===Infinity)ferme();return}
  if(L.on){if(L.vers>=0){clearTimeout(L.t);L.vers=-1;document.querySelector('#lecteur .saut').hidden=true}return ferme()}
  if(pile.length>1){pile.pop();return dessine()}
  if(!pile.length||!D.compte)return quitte();
  if(!$('menu').contains(cur)){memoire=cur;defY(0);return vise($('menu').querySelector('.ici')||$('menu').querySelector('.f'))}
  boite('Quitter UTOPIA ?','',[['Rester'],['Quitter',quitte]])}
function quitte(){sorti=true;['Hisense_Exit','Hisense_CloseApp'].forEach(function(f){try{if(typeof window[f]==='function')window[f]()}catch(e){}});try{history.go(-2)}catch(e){}setTimeout(function(){try{window.close()}catch(e){}},300)}
// Le retour du navigateur passe aussi par là
var sorti=false;history.pushState({u:1},'');addEventListener('popstate',function(){if(sorti)return;history.pushState({u:1},'');retour()});
function garde(){var h=haute(),p=$('page');if(!h)return;h.y=Y0;h.x={};p.querySelectorAll('.rang,.bulles').forEach(function(r){if(r.x)h.x[r.dataset.r]=r.x});h.z=cur&&p.contains(cur)?cur.dataset.z:memoire&&p.contains(memoire)?memoire.dataset.z:h.z}
function ouvre_(v,a){if(pile.length)garde();pile.push(Object.assign({v:v},a||{}));dessine()}
function menuVers(v){pile=[{v:v}];memoire=null;dessine();}
var plus=null;
function suite(){if(plus&&!suite.h&&Y0+innerHeight*2.5>$('fil').offsetHeight)suite.h=setTimeout(function(){suite.h=0;if(plus&&Y0+innerHeight*2.5>$('fil').offsetHeight){var f=plus;plus=null;f();images(cur);suite()}},30)}
function dessine(){var t0=performance.now(),q=haute();dessine_();if(q)requestAnimationFrame(function(){setTimeout(function(){var x=Math.round(performance.now()-t0);if(x>(N.p[q.v]||0))N.p[q.v]=x},0)})}
function dessine_(){var h=haute(),p;if(!h)return;plus=null;$('page').innerHTML='<div id="fil"></div>';p=$('fil');Y0=0;if(cur)cur.classList.remove('la');cur=null;document.body.classList.toggle('seul',h.v==='lier');
  $('menu').querySelectorAll('.f').forEach(function(x){x.classList.toggle('ici',x.dataset.z===(pile[0].v))});
  PAGES[h.v](p,h);
  for(var r in h.x||{}){var e=p.querySelector('[data-r="'+CSS.escape(r)+'"]');if(e)defX(e,h.x[r])}
  if(h.y)defY(h.y);
  var c=null;if(h.z)c=Array.from(p.querySelectorAll('.f')).find(function(x){return x.dataset.z===h.z});
  vise(c||p.querySelector('[data-d]')||p.querySelector('.f')||$('menu').querySelector('.f'));images(cur);if(vise.souris)tard();suite()}

// ---- Morceaux ----
var PX=function(){return innerWidth*(devicePixelRatio||1)};
function photo(u,t){var i=new Image();i.decoding='async';i.onerror=function(){i.remove()};i.dataset.s=petite(u,t||(PX()>1500?'w342':'w185'));return i}
function carte(x,rg,o){o=o||{};var tv=x.k[0]==='c',e=el('a f'+(tv?' tv':'')+(o.large?' large':'')),i=el('i');e.dataset.z=rg+'|'+x.k;if(!x.i)i.appendChild(el('sans',x.t));if(x.i)i.appendChild(photo(x.i));
  var a=x.k[0]==='f'?part(x):0;if(a>.01&&a<.94){var b=el('av');b.innerHTML='<b style="width:'+Math.round(a*100)+'%"></b>';i.appendChild(b)}
  if(x.k[0]==='f'&&fini(x)){var w=el('coche');w.innerHTML=icone_('ok');i.appendChild(w)}
  if(x.k[0]==='s'&&o.genre)i.appendChild(el('genre','Série'));
  e.appendChild(i);e.appendChild(el('n',(o.nom||x.t)));e.onclick=o.clic||function(){choisit(x,o.liste)};return e}
function choisit(x,l){var c=x.k[0];if(c==='f')ouvre_('film',{k:x.k});else if(c==='s')ouvre_('serie',{k:x.k});else{garde();l=l||[x];joue({genre:'live',liste:l,i:Math.max(0,l.indexOf(x))})}}
// Carte large de « Continuer à regarder »
function reprise(c){var x=c.x,v=c.v,e=el('a f large'),i=el('i'),u=x.f||v.backdrop||(v.type==='episode'?v.image:'')||x.i;e.dataset.z='continuer|'+x.k;if(u){var p=photo(u,'w780');i.appendChild(p)}
  var b=el('bas'),r=Math.max(0,v.dur-v.pos);b.appendChild(el('gras',x.t));b.appendChild(el('',(v.type==='episode'?'S'+v.season+' É'+v.ep+' · ':'')+'Reste '+(r>=3600?Math.floor(r/3600)+'h'+('0'+Math.floor(r/60)%60).slice(-2):Math.ceil(r/60)+' min')));i.appendChild(b);var a=el('av');a.innerHTML='<b style="width:'+Math.round(v.dur?v.pos/v.dur*100:0)+'%"></b>';i.appendChild(a);e.appendChild(i);
  e.onclick=function(){if(x.k[0]==='f')lireFilm(x);else ouvre_('serie',{k:x.k})};return e}
function rangee(p,nom,l,o){if(!l.length)return;p.appendChild(el2('h2',nom));var w=el('rangee'),r=el('rang');r.dataset.r=nom;l.forEach(function(x){r.appendChild(o&&o.carte?o.carte(x):carte(x,nom,{liste:l,large:x.k[0]==='c'}))});w.appendChild(r);fleches(w,r);p.appendChild(w)}
function fleches(w,r){['g','d'].forEach(function(k){var f=el('fl '+k,k==='g'?'\u2039':'\u203a');f.onclick=function(e){e.stopPropagation();defX(r,(r.x||0)+(k==='g'?-1:1)*w.clientWidth*.7,true);tard()};w.appendChild(f)})}
function el2(t,x){var e=document.createElement(t);if(x!=null)e.textContent=x;return e}
function etoile(x){return x>0?'★ '+(Math.round(x*10)/10).toString().replace('.',','):''}
function melange(n){return function(a,b){return((a.id*7919+n)%10007)-((b.id*7919+n)%10007)}}

// Fondu peint avec l'image (un masque serait recalculé à chaque image par la TV)
var FONDU='linear-gradient(90deg,#08080e 0%,#08080e00 55%),linear-gradient(0deg,#08080e 0%,#08080e00 45%),';
// Fiches : résumé et image du fournisseur, gardés en mémoire
var fiches={},enVol={};
function fiche(x){return enVol[x.k]||(enVol[x.k]=cherFiche(x).finally(function(){delete enVol[x.k]}))}
async function cherFiche(x){if(fiches[x.k])return fiches[x.k];var d=await dbLis('i'+x.k);if(!d||d.tm==null&&x.k[0]==='s'||Date.now()-d.quand>(x.k[0]==='s'?864e5:6048e5)){var j=await catalogue(D.compte,x.k[0]==='f'?'get_vod_info':'get_series_info',x.k[0]==='f'?{vod_id:x.id}:{series_id:x.id},2);d=resume(j||{},x);dbMet('i'+x.k,d)}return fiches[x.k]=d}
function resume(j,x){var i=j.info&&!Array.isArray(j.info)?j.info:{},d={quand:Date.now(),tm:+(i.tmdb||i.tmdb_id)||x.tm||0,p:String(i.plot||i.description||x.p||'').trim(),f:image(i.backdrop_path)||image(i.cover_big)||'',g:String(i.genre||'').replace(/\s*[\/,|]\s*/g,', '),a:String(i.releasedate||i.release_date||i.releaseDate||i.year||'').slice(0,4),du:+i.duration_secs||0,ac:String(i.cast||i.actors||'').split(',').slice(0,4).join(', ')};
  if(!d.du&&/^\d+:\d+:\d+/.test(i.duration||'')){var t=i.duration.split(':');d.du=t[0]*3600+t[1]*60}
  if(j.episodes){var E=j.episodes,l=[];(Array.isArray(E)?E:Object.keys(E).map(function(k){return E[k]})).forEach(function(s){(Array.isArray(s)?s:[s]).forEach(function(e){if(!e||!e.id)return;var inf=e.info&&!Array.isArray(e.info)?e.info:{};l.push({k:'e'+e.id,id:+e.id,s:+e.season||+inf.season||1,ep:+e.episode_num||0,n:String(e.title||''),e:e.container_extension||'mp4',i:image(inf.movie_image),p:String(inf.plot||'').slice(0,300),d:+inf.duration_secs||0})})});l.sort(function(a,b){return a.s-b.s||a.ep-b.ep});d.ep=l}
  return d}
function nomEp(e){var t=String(e.n).replace(/^.*?S\d+\s*E\d+\s*[-–:.]*\s*/i,'').trim();return e.ep+'. '+(t&&t!==e.n||!/S\d+\s*E\d+/i.test(e.n)?t||'Épisode '+e.ep:'Épisode '+e.ep)}
function joueEp(x,l,i,debut){garde();joue({genre:'series',i:i,debut:debut||0,liste:l.map(function(e){return Object.assign({},e,{t:x.t,nom:nomEp(e),tm:(fiches[x.k]||{}).tm||x.tm||0,st:'Saison '+e.s+' · '+nomEp(e),serie:x.k})})})}
function enCours(x,l){var v=dernierEp(x);if(!v)return 0;var i=l.findIndex(function(e){return'ep:'+e.id===v.cle});if(i<0)i=l.findIndex(function(e){return e.s===+v.season&&e.ep===+v.ep});if(i<0)return 0;return v.done&&i+1<l.length?i+1:i}
function infos(x,d){return[x.k[0]==='s'?'Série':'Film',d&&d.a||x.a,d&&d.du?Math.floor(d.du/3600)+'h'+('0'+Math.floor(d.du/60)%60).slice(-2):'',etoile(x.r),d&&d.g?d.g.split(', ').slice(0,3).join(', '):''].filter(Boolean).join('   ·   ')}

var PAGES={
accueil:function(p,h){
  var rf=memo('rf',function(){return uniques(D.films.filter(D.ok),40)}),rs=memo('rs',function(){return uniques(D.series.filter(D.ok),30)});
  if(!h.u){var c=rf.filter(function(x){return x.r>=6&&x.i}).slice(0,15).concat(rs.filter(function(x){return x.f&&x.p}).slice(0,10));h.u=(c.length?c:rf.concat(rs))[Math.floor(Math.random()*(c.length||1))]}
  var x=h.u;if(x){var u=el('une haute'),g=el('img');u.appendChild(g);u.appendChild(el2('h1',x.t));var n=el('infos',infos(x)),t=el2('p',x.p||'');u.appendChild(n);u.appendChild(t);var b=el('bts');
    b.appendChild(grand(x.k[0]==='f'?'Regarder':'Voir la série',function(){if(x.k[0]==='f')lireFilm(x);else ouvre_('serie',{k:x.k})},'une1'));b.appendChild(rondB('infos','Plus d\'infos',function(){choisit(x)},'une2'));u.appendChild(b);p.appendChild(u);
    var met=function(f){if(f)g.style.backgroundImage=FONDU+'url("'+petite(f,PX()>1500?'w1280':'w780')+'")'};met(x.f);fiche(x).then(function(d){met(d.f);if(d.p)t.textContent=d.p;n.textContent=infos(x,d)}).catch(function(){})}
  rangee(p,'Continuer à regarder',enCoursTout().slice(0,20),{carte:reprise});
  var ml=F.map(parCle).filter(Boolean);rangee(p,'Ma liste',ml.slice(0,30),{carte:function(x){return carte(x,'Ma liste',{liste:ml.filter(function(y){return y.k[0]===x.k[0]}),large:x.k[0]==='c',genre:1})}});
  rangee(p,'Films ajoutés récemment',rf.slice(0,24));rangee(p,'Séries mises à jour',rs.slice(0,24));
  rangee(p,'Chaînes récentes',R.map(function(i){return D.par['c'+i]}).filter(Boolean).slice(0,15));
  // Les rayons se dessinent au fur et à mesure qu'on descend
  var a=[],j=new Date().getDate()*31;D.rf.forEach(function(r,i){if(!ADULTE.test(r.n)){if(!/s[eé]ries?\b|\bsaisons?\b/i.test(r.n))a.push(['f',r]);if(D.rs[i>>1]&&i%2&&!ADULTE.test(D.rs[i>>1].n))a.push(['s',D.rs[i>>1]])}});a=a.slice(0,24);var i=0;
  function encore(){for(var n=0;n<3&&i<a.length;i++){var q=a[i],l=duRayon(q[0],q[1].id);if(l.length<6)continue;l=memo('r'+j+q[0]+q[1].id,function(){return uniques(l.slice(0,400).sort(melange(j)),20)});rangee(p,(q[0]==='s'?'Séries · ':'Films · ')+q[1].n,l);n++}if(i<a.length)plus=encore;h.i=Math.max(h.i||0,i)}
  encore();while(plus&&i<(h.i||0)){plus=null;encore()}},
films:function(p,h){rayonnage(p,h,'Films',D.films,D.rf)},series:function(p,h){rayonnage(p,h,'Séries',D.series,D.rs)},chaines:function(p,h){rayonnage(p,h,'Chaînes',D.chaines,D.rc)},
film:function(p,h){var x=D.par[h.k];if(!x)return p.appendChild(el('vide','Ce film n\'est plus au catalogue.'));var o=pos(x);entete(p,x,function(b){
    b.appendChild(grand(o?'Reprendre à '+duree(o):'Regarder',function(){lireFilm(x)},'lire'));if(o)b.appendChild(rondB('debut','Depuis le début',function(){lireFilm(x,0)}))},function(b){
    var w=versions(x);if(w.length>1)b.appendChild(rondB('versions','Versions ('+w.length+')',function(){boite('Choisir la version','Les versions 4K peuvent ne pas passer dans le navigateur de la TV.',w.slice(0,8).map(function(y){return[y.n,function(){lireFilm(y)}]}))}));
    var v=fini(x);b.appendChild(rondB(v?'moins_':'vu',v?'Marquer non vu':'Marquer vu',function(){marque(x,!v);garde();dessine()},'vu'))});
  var l=uniques(duRayon('f',x.c).slice(0,400).filter(function(y){return y.k!==x.k}).sort(melange(x.id)),19).filter(function(y){return y.t!==x.t});rangee(p,'Dans le même rayon',l)},
serie:function(p,h){var x=D.par[h.k];if(!x)return p.appendChild(el('vide','Cette série n\'est plus au catalogue.'));var z=el(''),bs;entete(p,x,function(b){bs=b});p.appendChild(z);z.appendChild(el('vide','Je charge les épisodes…'));
  function met(d){z.innerHTML='';var l=d.ep||[];if(!l.length)return z.appendChild(el('vide','Aucun épisode pour l\'instant.'));var i=enCours(x,l),e=l[i],pr=pos(Object.assign({serie:x.k},e));
    bs.insertBefore(grand((dernierEp(x)?'Reprendre':'Regarder')+' S'+e.s+' É'+e.ep,function(){joueEp(x,l,i,pr)},'lire'),bs.firstChild);
    var S=[];l.forEach(function(y){if(S.indexOf(y.s)<0)S.push(y.s)});if(h.s==null)h.s=e.s;
    var bu=el('bulles');bu.dataset.r='saisons';S.forEach(function(s){bu.appendChild(bouton(s?'Saison '+s:'Bonus',function(){h.s=s;h.z='s'+s;garde();h.z='s'+s;dessine()},s===h.s?'ici':'','s'+s))});z.appendChild(bu);
    var li=el('');li.style.paddingLeft='1.4rem';l.forEach(function(y,n){if(y.s!==h.s)return;var r=el('ep f'+(fini(y)?' vu':''));r.dataset.z=y.k;var v=el('v');if(y.i)v.style.backgroundImage='url("'+petite(y.i,'w300')+'")';var q=part(y);if(q>.01){var av=el('av');av.innerHTML='<b style="width:'+Math.round(q*100)+'%"></b>';v.appendChild(av)}r.appendChild(v);var t=el('');t.appendChild(el('t',nomEp(y)));t.appendChild(el('d',(y.d?Math.round(y.d/60)+' min   ':'')+y.p));r.appendChild(t);r.onclick=function(){joueEp(x,l,n,pos(y))};li.appendChild(r)});z.appendChild(li)}
  if(fiches[x.k])met(fiches[x.k]);else fiche(x).then(function(d){if(haute()===h&&!L.on){met(d);if(!cur||!cur.dataset.z||cur.dataset.z==='liste')vise(bs.firstChild)}}).catch(function(e){if(haute()===h){z.innerHTML='';z.appendChild(el('vide','Les épisodes ne chargent pas : '+e.message));z.appendChild(bouton('Réessayer',dessine))}})},
recherche:function(p,h){h.q=h.q||'';var r=el('rech haute'),g=el(''),t=el('tape',h.q||'Recherche'),c=el('clavier');g.appendChild(t);g.appendChild(c);
  'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'.split('').forEach(function(l){var b=el('f',l);b.dataset.z='t'+l;b.onclick=function(){tape(l)};c.appendChild(b)});
  [['Espace',' '],['Effacer',null],['Tout effacer','']].forEach(function(l){var b=el('f x2',l[0]);b.dataset.z=l[0];b.onclick=function(){if(l[1]==='')h.q='';tape(l[1]===''?'':l[1])};c.appendChild(b)});
  var z=el('res');r.appendChild(g);r.appendChild(z);p.appendChild(r);h.t=t;h.r=z;cherche(h)},
reglages:function(p){p.appendChild(titrePage('Réglages'));var b=el('colonne');
  b.appendChild(bouton('Mettre à jour le catalogue',function(){demarre(true)}));
  if(typeof HiUtils_createRequest==='function')b.appendChild(bouton('Mettre UTOPIA sur l\'accueil de la TV',icone));
  b.appendChild(bouton(PROFIL?'Profil : '+PROFIL.n:'Synchroniser avec mes appareils',function(){choixProfil(true)},'','profil'));
  b.appendChild(bouton('Comptes rendus techniques : '+(S.lis('rapport',1)?'oui':'non'),function(){S.met('rapport',S.lis('rapport',1)?0:1);garde();dessine()},'','rapport'));
  b.appendChild(bouton('Changer de compte',function(){boite('Changer de compte ?','Les identifiants seront effacés de cette TV. Tes autres appareils ne changent pas.',[['Non'],['Oui',function(){D.compte=null;PROFIL=null;P={};F=[];R=[];fiches={};['compte','profil','bac.ici'].forEach(S.ote);dbMet('catalogue',null);menuVers('lier')}]])}));p.appendChild(b);
  p.appendChild(el('vide',(PROFIL?Y.faute||'Reprises et liste synchronisées'+(Y.quand?' à '+new Date(Y.quand).toLocaleTimeString('fr-FR',{hour:'2-digit',minute:'2-digit'}):'')+'.':'')+' Version '+version+'.'));p.appendChild(el('vide',D.films.length.toLocaleString('fr-FR')+' films, '+D.series.length.toLocaleString('fr-FR')+' séries, '+D.chaines.length.toLocaleString('fr-FR')+' chaînes. Catalogue du '+new Date(D.quand).toLocaleString('fr-FR',{day:'numeric',month:'long',hour:'2-digit',minute:'2-digit'})+'.'))},
lier:function(p){var code=Array.from(crypto.getRandomValues(new Uint32Array(6))).map(function(x){return LETTRES[x%LETTRES.length]}).join(''),z=el('lie'),c=document.createElement('canvas'),t=el('tx');
  var a=location.origin+location.pathname.replace(/tele\/.*$/,'lier/'),q=qrcode(0,'M');q.addData(a+'#'+code);q.make();var n=q.getModuleCount();c.width=c.height=(n+8)*8;var g=c.getContext('2d');g.fillStyle='#fff';g.fillRect(0,0,c.width,c.width);g.fillStyle='#000';for(var y=0;y<n;y++)for(var x=0;x<n;x++)if(q.isDark(y,x))g.fillRect((x+4)*8,(y+4)*8,8,8);
  t.appendChild(el('marque','UTOPIA'));t.appendChild(el2('p','Prends ce carré en photo avec ton téléphone, puis entre tes identifiants dessus.'));t.appendChild(el2('p','Ou va sur '+(a.replace(/^https?:\/\//,'').replace(/\/$/,''))+' et tape ce code :'));t.appendChild(el('c',code));z.appendChild(c);z.appendChild(t);p.appendChild(z);$('voile').style.display='none';attend(code)}};

async function attend(code){var moi=attend.n=(attend.n||0)+1,d=Date.now(),s=await salle(code);
  while(attend.n===moi&&!D.compte){if(Date.now()-d>15*60000)return dessine();
    try{var j=await rpc('utopia_lire',{p_id:s.id,p_rev:0});if(j&&j.contenu){var c=await retire(code);if(c&&c.s){D.compte=c;S.met('compte',c);return demarre(true)}}}catch(e){}
    await new Promise(function(r){setTimeout(r,3000)})}}
function titrePage(t){var e=el('titre haute');e.appendChild(el2('h1',t));return e}
function rayonnage(p,h,nom,l,ray){p.appendChild(titrePage(nom));var b=el('bulles');b.dataset.r='bulles';function bul(id,n){b.appendChild(bouton(n,function(){h.c=id;h.n=0;h.y=0;h.x={};b.x&&(h.x.bulles=b.x);h.z='b'+id;dessine()},(h.c||'')===id?'ici':'','b'+id))}
  bul('','Tout');if(F.some(function(k){var x=parCle(k);return x&&l[0]&&x.k[0]===l[0].k[0]}))bul('*','Ma liste');ray.slice().sort(function(a,b){return ADULTE.test(a.n)-ADULTE.test(b.n)}).forEach(function(r){bul(r.id,r.n)});var w=el('rangee');w.appendChild(b);p.appendChild(w);
  var tv=nom==='Chaînes',gr=tv?'c':nom==='Séries'?'s':'f',x=h.c==='*'?uniques(F.map(parCle).filter(function(x){return x&&x.k[0]===gr})):memo('t'+gr+(h.c||''),function(){return uniques(h.c?duRayon(gr,h.c):l.filter(D.ok))});
  var g=el('grille'+(tv?' tvs':''));p.appendChild(g);if(!x.length)p.appendChild(el('vide','Rien ici pour l\'instant.'));var i=0;
  function encore(){var f=Math.min(x.length,i+(tv?40:36)),d=document.createDocumentFragment();for(;i<f;i++)d.appendChild(carte(x[i],'g',{liste:x}));g.appendChild(d);h.n=Math.max(h.n||0,i);if(i<x.length)plus=encore}
  encore();while(plus&&i<(h.n||0)){plus=null;encore()}}
function entete(p,x,f,g2){var e=el('fiche haute'),g=el('img');e.style.minHeight='0';e.appendChild(g);e.appendChild(el2('h1',x.t));var n=el('infos',infos(x)),t=el2('p',x.p||''),a=el('gris'),b=el('bts');e.appendChild(n);e.appendChild(t);a.style.margin='0 0 1.2rem';e.appendChild(a);f(b);
  var aimeB=rondB('ajoute','Ma liste',function(){peintA(aime(x))},'liste');function peintA(o){aimeB.firstChild.innerHTML=icone_(o?'ok':'ajoute');aimeB.classList.toggle('oui',o);aimeB.lastChild.textContent=o?'Dans ma liste':'Ma liste'}peintA(F.indexOf(cle(x))>=0);b.appendChild(aimeB);if(g2)g2(b);e.appendChild(b);p.appendChild(e);
  var met=function(d){var u=d.f||x.f||x.i;if(u)g.style.backgroundImage=FONDU+'url("'+petite(u,PX()>1500?'w1280':'w780')+'")';if(d.p)t.textContent=d.p;n.textContent=infos(x,d);if(d.ac)a.textContent='Avec '+d.ac};met({});fiche(x).then(met).catch(function(){})}
function lireFilm(x,debut){garde();joue({genre:'movie',i:0,debut:debut!=null?debut:pos(x),liste:[x]})}
function tape(l){var h=haute();h.q=l===null?h.q.slice(0,-1):(h.q+l).toLowerCase().slice(0,30);h.t.textContent=h.q||'Recherche';clearTimeout(tape.h);tape.h=setTimeout(function(){if(haute()===h)cherche(h)},250)}
function cherche(h){var q=simple(h.q),z=h.r,m=q.split(' ');z.innerHTML='';if(q.length<2)return z.appendChild(el('vide','Écris au moins 2 lettres.'));
  function trouve(l,n){var r=[];l.forEach(function(x){var s=x.z||(x.z=simple(x.t));if(m.every(function(w){return s.indexOf(w)>=0})&&D.ok(x))r.push([s===q?0:s.indexOf(q)===0?1:(' '+s).indexOf(' '+q)>=0?2:3,x])});r.sort(function(a,b){return a[0]-b[0]||b[1].q-a[1].q});return uniques(r.map(function(x){return x[1]}),n)}
  var ok=false;[['Films',D.films,16],['Séries',D.series,12],['Chaînes',D.chaines,12]].forEach(function(t){var l=trouve(t[1],t[2]);if(!l.length)return;ok=true;var e=el2('h2',t[0]);e.style.margin='0 0 .2rem 1.4rem';z.appendChild(e);var g=el('grille');l.forEach(function(x){g.appendChild(carte(x,t[0],{liste:l}))});z.appendChild(g)});
  if(!ok)z.appendChild(el('vide','Rien trouvé pour « '+h.q+' ».'))}

// ---- Icône sur l'accueil : on ajoute une ligne à la liste de la TV, sans toucher au reste ----
function icone(){boite('Mettre l\'icône sur l\'accueil ?','J\'ajoute UTOPIA à la liste des applis de ta TV. Les autres applis ne bougent pas.\nEnsuite, débranche la TV 10 secondes puis rebranche-la.',[['Ajouter',function(){
  var P={path:'websdk/Appinfo.json',mode:6};function lit(){var r=HiUtils_createRequest('fileRead',P);if(!r||!r.ret)throw Error('la TV refuse de lire sa liste d\'applis');var j=JSON.parse(r.msg);if(!j||!Array.isArray(j.AppInfo))throw Error('la liste de la TV est illisible');return{brut:r.msg,j:j}}
  function ecrit(t){var r=HiUtils_createRequest('fileWrite',Object.assign({writedata:t},P));return!!(r&&r.ret)}
  try{var a=lit(),u=location.origin+location.pathname,im=u.replace(/[^/]*$/,'')+'icone.png',n=a.j.AppInfo.length,i=a.j.AppInfo.findIndex(function(x){return x&&x.Id==='utopia-tele'});S.met('sauvegarde-applis',a.brut);
    var e={Id:'utopia-tele',AppName:'UTOPIA',Title:'UTOPIA',URL:u,StartCommand:u,IconURL:im,Icon_96:im,Image:im,Thumb:im,Type:'Browser',InstallTime:new Date().toISOString().slice(0,10),RunTimes:0,StoreType:'custom',PreInstall:false};
    if(i<0)a.j.AppInfo.push(e);else a.j.AppInfo[i]=e;if(!ecrit(JSON.stringify(a.j)))throw Error('la TV refuse l\'ajout');
    var b=null;try{b=lit()}catch(x){}if(!b||b.j.AppInfo.length!==n+(i<0?1:0)){ecrit(a.brut);throw Error('l\'ajout n\'a pas tenu, j\'ai remis la liste comme avant')}
    try{var m=JSON.stringify({type:'APPMessage',MsgType:'appControl',action:'updateAppState',source:'browser',startAppType:2,param:{event:'AllAppsUpdate',SubModuleName:'AllApps',startFrom:'',appInfo:'utopia-tele'}}),o=window.omi_platform||window.opera_omi;if(o&&o.sendPlatformMessage)o.sendPlatformMessage(m)}catch(x){}
    S.met('icone',1);boite('C\'est ajouté','Débranche la TV 10 secondes, rebranche-la, puis regarde à la fin de la liste des applis.',[['OK']])
  }catch(x){boite('L\'icône n\'a pas pu être ajoutée',x.message+'.\nMets plutôt cette page en favori dans le navigateur, ça ouvre pareil.',[['OK']])}}],['Plus tard']])}

// ---- Profils synchronisés : trouvés tout seuls avec l'abonnement ----
async function choixProfil(demande){var l=[];if(demande)mot('Je cherche tes appareils…');try{l=await profils()}catch(e){if(demande)boite('Pas de réponse','Réessaie dans un moment.',[['OK']]);return}
  if(!l.length){if(demande)boite('Aucun appareil trouvé','Dans UTOPIA sur ton téléphone ou ton autre TV : Réglages, Mes appareils, puis Synchroniser mes appareils. Reviens ensuite ici.',[['OK']]);return}
  if(l.length===1&&!demande)return prendProfil(l[0]);
  if(L.on||!$('boite').hidden)return;
  boite('Qui regarde ?','Tes reprises et ta liste viennent de tes autres appareils.',l.slice(0,6).map(function(x){return[x.n,function(){prendProfil(x)}]}).concat([['Sans profil',function(){S.met('profil',{code:'',n:''});PROFIL=null;ouvreBac();if(pile.length)dessine()}]]))}
async function prendProfil(x){var premier=!S.lis('bac.'+x.code,null);if(premier&&!PROFIL){S.met('bac.'+x.code,{p:P,f:F,r:R})}PROFIL={code:x.code,n:x.n};S.met('profil',PROFIL);ouvreBac();var c=await synchro();mot(Y.faute||'Synchronisé avec le profil '+x.n);if(pile.length&&!L.on&&$('boite').hidden){if(haute().v==='accueil'){haute().u=null}garde();dessine()}}
function lanceSynchro(){var p=S.lis('profil',null);if(p&&p.code){synchro().then(function(c){if(c&&pile.length&&haute().v==='accueil'&&!L.on&&$('boite').hidden){garde();dessine()}})}else if(!p)choixProfil(false)}
setInterval(function(){if(!L.on&&!document.hidden)synchro()},180000);

// ---- Démarrage ----
var IC={recherche:'<circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/>',accueil:'<path d="M3 11 12 4l9 7v9h-6v-6H9v6H3z"/>',films:'<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M8 4v16M16 4v16M3 12h18"/>',series:'<rect x="3" y="6" width="18" height="13" rx="2"/><path d="M8 2l4 4 4-4"/>',chaines:'<path d="M5 8a10 10 0 0 0 0 8M19 8a10 10 0 0 1 0 8M8.500 10a5 5 0 0 0 0 4M15.500 10a5 5 0 0 1 0 4"/><circle cx="12" cy="12" r="1"/>',reglages:'<path d="M4 7h10M18 7h2M4 17h2M10 17h10"/><circle cx="16" cy="7" r="2"/><circle cx="8" cy="17" r="2"/>'};
[['recherche','Recherche'],['accueil','Accueil'],['films','Films'],['series','Séries'],['chaines','Chaînes'],['reglages','Réglages']].forEach(function(m){var b=el('f');b.dataset.z=m[0];b.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'+IC[m[0]]+'</svg><span>'+m[1]+'</span>';b.onclick=function(){menuVers(m[0])};$('menu').appendChild(b)});
function voile(x){var v=$('voile');v.style.display='flex';v.style.opacity=x?1:0;if(!x)setTimeout(function(){if(v.style.opacity==='0')v.style.display='none'},450)}
var charge_=false;
async function demarre(neuf){if(charge_)return;voile(true);$('etat').textContent='';
  if(!D.compte)D.compte=S.lis('compte',null);if(!D.compte){voile(false);return menuVers('lier')}
  var pr=S.lis('profil',null);PROFIL=pr&&pr.code?pr:null;ouvreBac();
  if(!neuf){var c=await dbLis('catalogue');if(c&&c.quand){prend(c);menuVers('accueil');voile(false);setTimeout(lanceSynchro,300);
    // Plus de 12 h : on rafraîchit sans rien bloquer
    if(Date.now()-c.quand>432e5)setTimeout(function(){if(L.on||charge_)return;charge_=true;charge(function(){}).catch(function(){}).then(function(){charge_=false})},20000);return}}
  charge_=true;try{document.body.classList.add('seul');await charge(function(t){$('etat').textContent=t});charge_=false;menuVers('accueil');voile(false);await Promise.race([Promise.resolve(lanceSynchro()),new Promise(function(r){setTimeout(r,1)})]);if(!S.lis('icone',0)&&typeof HiUtils_createRequest==='function'){(function propose(){setTimeout(function(){if(L.on||!$('boite').hidden||haute().v!=='accueil')return propose();S.met('icone',1);icone()},4000)})()}}
  catch(e){charge_=false;voile(false);if(D.films.length||D.chaines.length){menuVers('accueil');return mot('Pas de mise à jour : '+e.message)}
    pile=[{v:'vide'}];PAGES.vide=function(p){p.appendChild(el('vide','Le catalogue ne charge pas : '+e.message+'.'));var b=el('bts');b.style.padding='0 1.4rem';b.appendChild(bouton('Réessayer',function(){demarre(true)}));b.appendChild(bouton('Changer de compte',function(){D.compte=null;S.ote('compte');menuVers('lier')}));p.appendChild(b)};dessine()}}
addEventListener('pagehide',function(){if(L.on)note(true)});document.addEventListener('visibilitychange',function(){if(document.hidden){if(L.on)ferme()}else if(D.compte)synchro()});
demarre();
// Mises à jour toutes seules : si une nouvelle version est en ligne, la page se recharge (jamais pendant une vidéo)
var version=(document.querySelector('script[src^="appli.js"]').src.match(/v=(\d+)/)||[])[1],verifie_=0;
async function majAuto(){if(Date.now()-verifie_<600000)return;verifie_=Date.now();try{var t=await(await fetch('index.html?'+Date.now(),{cache:'no-store'})).text(),n=(t.match(/appli\.js\?v=(\d+)/)||[])[1];
  if(n&&+n>+version&&!L.on&&!charge_&&$('boite').hidden&&D.compte&&S.lis('maj',0)!==n){S.met('maj',n);location.replace(location.pathname+'?'+n)}}catch(e){}}
setTimeout(majAuto,5000);setInterval(majAuto,1800000);document.addEventListener('visibilitychange',function(){if(!document.hidden)majAuto()});
