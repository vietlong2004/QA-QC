const C='qc-1.21',F=["./", "index.html", "config.js", "manifest.webmanifest", "icon-192.png", "icon-512.png"];
self.addEventListener('install',e=>e.waitUntil(caches.open(C).then(c=>c.addAll(F.map(u=>new Request(u,{cache:'reload'})))).then(()=>skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(k=>Promise.all(k.filter(x=>x!=C).map(x=>caches.delete(x)))).then(()=>clients.claim())));
self.addEventListener('fetch',e=>{if(e.request.method!='GET'||new URL(e.request.url).origin!=location.origin)return;
const luu=r=>{if(r.ok){const k=r.clone();caches.open(C).then(c=>c.put(e.request,k))}return r},cu=()=>caches.match(e.request,{ignoreSearch:true});
if(e.request.url.endsWith('config.js')){e.respondWith(cu().then(r=>{const moi=fetch(e.request.url,{cache:'no-cache'}).then(luu);moi.catch(()=>0);return r||moi}));return}
e.respondWith(cu().then(r=>r||fetch(e.request).then(luu)))});
