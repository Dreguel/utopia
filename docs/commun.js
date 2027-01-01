// Passage des identifiants du téléphone à la TV : chiffrés avec un code à 6 lettres, effacés dès que la TV les a lus.
var BASE='https://lhhuyysxuuiaksvtafbd.supabase.co',CLE='sb_publishable_ODm0Tvz3G0rITXZHL7RI5w_g93rjwt7',LETTRES='23456789ABCDEFGHJKMNPQRSTUVWXYZ';
function propre(c){return c.toUpperCase().replace(/[^A-Z0-9]/g,'').replace(/[0O]/g,'Q').replace(/[1IL]/g,'J')}
async function salle(code){
  var k=await crypto.subtle.importKey('raw',new TextEncoder().encode(propre(code)),'PBKDF2',false,['deriveBits']);
  var b=new Uint8Array(await crypto.subtle.deriveBits({name:'PBKDF2',hash:'SHA-256',salt:new TextEncoder().encode('utopia|essai tv'),iterations:300000},k,512));
  return{id:Array.from(b.slice(32)).map(function(x){return('0'+x.toString(16)).slice(-2)}).join(''),cle:await crypto.subtle.importKey('raw',b.slice(0,32),'AES-GCM',false,['encrypt','decrypt'])}}
async function rpc(f,a){var r=await fetch(BASE+'/rest/v1/rpc/'+f,{method:'POST',headers:{'content-type':'application/json',apikey:CLE},body:JSON.stringify(a)});var t=await r.text();if(!r.ok)throw Error('réponse '+r.status);return t?JSON.parse(t):null}
async function depose(code,donnees){var s=await salle(code),iv=crypto.getRandomValues(new Uint8Array(12)),c=new Uint8Array(await crypto.subtle.encrypt({name:'AES-GCM',iv:iv},s.cle,new TextEncoder().encode(JSON.stringify(donnees)))),t=new Uint8Array(12+c.length);t.set(iv);t.set(c,12);
  var j=await rpc('utopia_ecrire',{p_id:s.id,p_rev:0,p_contenu:btoa(String.fromCharCode.apply(null,t)),p_court:true});if(!j||!j.ok)throw Error('refusé')}
async function retire(code){var s=await salle(code),j=await rpc('utopia_lire',{p_id:s.id,p_rev:0});if(!j||!j.contenu)return null;
  var t=Uint8Array.from(atob(j.contenu),function(c){return c.charCodeAt(0)}),d=JSON.parse(new TextDecoder().decode(await crypto.subtle.decrypt({name:'AES-GCM',iv:t.slice(0,12)},s.cle,t.slice(12))));
  await rpc('utopia_effacer',{p_id:s.id});return d}
var derniere=0;
// Doucement : le fournisseur refuse quand on demande trop vite. Trois essais, de plus en plus espacés.
async function catalogue(c,action,plus,max){
  for(var essai=0;;essai++){
    var libre=derniere+1500-Date.now();if(libre>0)await new Promise(function(r){setTimeout(r,libre)});
    derniere=Date.now();var j=null,faute='';
    try{var r=await fetch(BASE+'/functions/v1/utopia-catalogue',{method:'POST',headers:{'content-type':'application/json',apikey:CLE},body:JSON.stringify(Object.assign({serveur:c.s,nom:c.n,passe:c.p,action:action},plus||{}))});
      var x=await r.text();try{j=JSON.parse(x)}catch(e){faute='réponse illisible'}
      if(j&&!r.ok)faute=({fournisseur:'le fournisseur refuse',injoignable:'le fournisseur ne répond pas',adresse:'adresse du serveur incorrecte'}[j.erreur]||'erreur '+r.status)+(j.detail?' ('+j.detail+')':'');
      if(!faute)return j;if(j&&j.erreur==='adresse')throw Error(faute)
    }catch(e){if(!faute)faute=e.message;if(j&&j.erreur==='adresse')throw e}
    if(essai>=(max==null?3:max))throw Error(faute);
    await new Promise(function(r){setTimeout(r,[4000,10000,20000][essai])})}}
