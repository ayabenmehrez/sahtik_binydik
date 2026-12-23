// Fausse caisse pour la démonstration. Lancer : node tools/fausse_caisse.mjs
import http from 'node:http';

const API = 'https://fggotphftdskexawqkkk.supabase.co/functions/v1/integration';

const PAGE = `<!doctype html><meta charset="utf-8"><title>Caisse de démonstration</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<style>
body{font-family:system-ui;background:#f4fbfa;color:#0b3138;max-width:760px;margin:0 auto;padding:24px 16px}
header{display:flex;align-items:center;gap:20px;margin-bottom:20px}
header b{font-size:56px;color:#0b8a6f;line-height:1}
h1{margin:0;font-size:30px} header p{margin:4px 0 0}
.carte{background:#fff;border-radius:18px;padding:18px;margin-bottom:16px;box-shadow:0 2px 12px #0b8a6f22}
.ligne{display:flex;gap:12px;flex-wrap:wrap;align-items:center}
input,select{font-size:16px;padding:14px;border:1px solid #cfe5df;border-radius:12px;background:#fff;box-sizing:border-box}
#cle{width:100%;margin-bottom:12px} #produit{flex:1;min-width:220px} #qte{width:110px}
h2{font-size:20px;border-bottom:2px solid #cfe5df;padding-bottom:10px}
.sc{display:flex;align-items:center;gap:16px;width:100%;margin:8px 0;padding:10px 16px;font-size:16px;text-align:left;color:#0b3138;background:#fff;border:1px solid #cfe5df;border-radius:14px;cursor:pointer}
.sc:hover{background:#e3f4ef}
.sc i{flex:none;width:36px;height:36px;border-radius:50%;background:#2fbf9a;color:#fff;font-style:normal;font-weight:700;display:grid;place-items:center}
.sc span{flex:1} .sc small{display:block;color:#557}
.sc::after{content:"\\203A";font-size:26px;color:#0b8a6f}
#journal div{background:#e3f4ef;border-radius:14px;padding:14px 18px;margin:8px 0}
</style>
<header><b>&#10010;</b><div><h1>Caisse de démonstration</h1><p>Simulez une vente comme en situation réelle</p></div></header>
<div class="carte">
<input id="cle" type="password" placeholder="Clé de la caisse (hc_...)">
<div class="ligne">
<span>&#128138;</span>
<select id="produit">
<option value="6190000000011">Paracétamol 500 mg</option>
<option value="6190000000042">Ibuprofène 400 mg</option>
<option value="6190000000127">Cétirizine 10 mg</option>
<option value="6190000000066">Amoxicilline 1 g</option>
<option value="6190000000073">Amoxicilline/Acide clavulanique 1 g</option>
</select>
<span>&#128230;</span>
<input id="qte" type="number" min="1" value="1" aria-label="Quantité">
</div></div>
<div class="carte"><h2>&#9654; Scénarios de simulation</h2>
<button class="sc" onclick="normale()"><i>1</i><span>Vente normale</span></button>
<button class="sc" onclick="doublon()"><i>2</i><span>Renvoyer la même vente</span></button>
<button class="sc" onclick="inconnu()"><i>3</i><span>Code-barres inconnu</span></button>
<button class="sc" onclick="trop()"><i>4</i><span>Stock insuffisant</span></button>
<button class="sc" onclick="normale()"><i>5</i><span>Vendre des boîtes réservées<small>(réservez d’abord, puis réglez la quantité)</small></span></button>
</div>
<div id="journal"></div>
<script>
let derniere = null;
const val = id => document.getElementById(id).value;
function noter(t){const d=document.createElement('div');d.textContent=new Date().toLocaleTimeString()+' : '+t;document.getElementById('journal').prepend(d);}
async function envoyer(v){
  try{
    const r = await fetch('/vente',{method:'POST',headers:{'x-api-key':val('cle').trim()},body:JSON.stringify(v)});
    const j = await r.json();
    const res = j.resultats ? j.resultats[0] : j;
    const textes = {ok:'Vente acceptée, le stock baisse.',deja_traite:'Déjà reçue, rien ne change.',a_corriger:'À corriger : ouvrez les alertes.',cle_invalide:'Clé refusée.'};
    noter((textes[res.code]||res.code)+' (quantité '+v.quantite+')');
  }catch(e){noter('Erreur : '+e.message);}
}
function vente(code,q){derniere={event_id:'demo-'+Date.now(),code_barres:code,quantite:q};envoyer(derniere);}
function normale(){vente(val('produit'),Number(val('qte')));}
function doublon(){derniere?envoyer(derniere):noter('Faites d\\'abord une vente.');}
function inconnu(){vente('9999999999999',1);}
function trop(){vente(val('produit'),9999);}
</script>`;

http.createServer(async (req, res) => {
  if (req.method === 'GET' && req.url === '/') {
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    return res.end(PAGE);
  }
  if (req.method === 'POST' && req.url === '/vente') {
    let corps = '';
    for await (const morceau of req) corps += morceau;
    try {
      const r = await fetch(API + '/ventes', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-api-key': String(req.headers['x-api-key'] ?? '') },
        body: corps,
      });
      res.writeHead(r.status, { 'Content-Type': 'application/json' });
      return res.end(await r.text());
    } catch {
      res.writeHead(502, { 'Content-Type': 'application/json' });
      return res.end('{"code":"connexion_impossible"}');
    }
  }
  res.writeHead(404);
  res.end();
}).listen(3000, '127.0.0.1', () => console.log('Caisse : http://localhost:3000'));