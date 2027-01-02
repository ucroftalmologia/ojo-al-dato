/* Deja abrir el sitio sin internet para consultar el rol de guardias y Emergencias.
   Siempre intenta primero la red; la copia guardada solo se usa si no hay conexión. */
var CAJA='ojo-1',LIB='https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.121.0/dist/umd/supabase.js';
self.addEventListener('install',function(e){e.waitUntil(caches.open(CAJA).then(function(c){return Promise.all([c.add(new Request('./',{cache:'reload'})),c.add(new Request(LIB,{mode:'cors'}))]);}).then(function(){return self.skipWaiting();}));});
self.addEventListener('activate',function(e){e.waitUntil(caches.keys().then(function(ks){return Promise.all(ks.map(function(k){return k===CAJA?null:caches.delete(k);}));}).then(function(){return self.clients.claim();}));});
self.addEventListener('fetch',function(e){var r=e.request;if(r.method!=='GET')return;
  if(r.mode==='navigate'){e.respondWith(new Promise(function(si,no){var listo=false;
      function copia(){return caches.match('./').then(function(x){if(x&&!listo){listo=true;si(x);}return !!x;});}
      var t=setTimeout(copia,6000);
      fetch(r).then(function(x){clearTimeout(t);if(x.ok){var y=x.clone();caches.open(CAJA).then(function(c){c.put('./',y);});}if(!listo){listo=true;si(x);}},function(err){clearTimeout(t);copia().then(function(hay){if(!hay&&!listo){listo=true;no(err);}});});}));return;}
  if(r.url===LIB)e.respondWith(caches.match(LIB).then(function(x){return x||fetch(r);}));
});
