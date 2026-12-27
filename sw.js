'use strict';
const ROOT=new URL(self.registration.scope);
const PREFIX='ocwiki-pwa:'+ROOT.pathname+':';
const CACHE=PREFIX+'9.0.13-community-mobile-r2';
const SHELL=new URL('index.html',ROOT).href;
const MAKER=new URL('sheet-maker.html',ROOT).href;
const TEMPLATES=new URL('wiki-templates.html',ROOT).href;
const STATIC=['manifest.webmanifest','icon-192.png','icon-512.png','icon-maskable.png'].map(p=>new URL(p,ROOT).href);
// 다른 주소로 넘어간 응답을 그대로 보관하면 오프라인에서 열리지 않으므로, 내용만 새로 담아 보관한다.
async function keepPage(cache,key,response){
 if(!response.ok||!response.headers.get('content-type')?.includes('text/html'))throw Error('page');
 const headers=new Headers();for(const name of ['content-type','content-security-policy','x-content-type-options','referrer-policy'])if(response.headers.get(name))headers.set(name,response.headers.get(name));
 await cache.put(key,new Response(await response.blob(),{status:200,headers}));
}
const HOME=new URL('home/',ROOT).href;
self.addEventListener('install',event=>event.waitUntil((async()=>{
 const cache=await caches.open(CACHE);
 await keepPage(cache,SHELL,await fetch(new Request(SHELL,{cache:'reload'})));
 // Missing optional icon or manifest files must not prevent activation.
 await Promise.allSettled(STATIC.map(url=>cache.add(new Request(url,{cache:'reload'}))));
 await self.skipWaiting();
})()));
self.addEventListener('activate',event=>event.waitUntil((async()=>{
 for(const key of await caches.keys())if(key.startsWith(PREFIX)&&key!==CACHE)await caches.delete(key);
 await self.clients.claim();
})()));
self.addEventListener('fetch',event=>{
 const req=event.request,url=new URL(req.url);
 if(req.method!=='GET'||url.origin!==ROOT.origin)return;
 // No caching of API requests, public-server lists, shared URL query strings or private data.
 if(req.mode==='navigate'&&(!url.search||url.search==='?platform=android')&&(url.pathname===ROOT.pathname||url.pathname===new URL(SHELL).pathname)){
  event.respondWith((async()=>{
   const cache=await caches.open(CACHE);
   try{const response=await fetch(req,{cache:'no-cache'});if(response.ok&&!response.redirected&&response.headers.get('content-type')?.includes('text/html')){try{event.waitUntil(cache.put(SHELL,response.clone()).catch(()=>{}))}catch{}}return response;}
   catch{ return await cache.match(SHELL)||new Response('오프라인입니다. 인터넷 연결 후 다시 열어 주세요.',{status:503,headers:{'Content-Type':'text/plain; charset=utf-8'}}); }
  })());
 }else if(req.mode==='navigate'&&(url.pathname+'/').startsWith(new URL(HOME).pathname)){
  // 내 홈페이지: 인터넷이 없으면 화면만 열어 안내를 보여 준다
  event.respondWith((async()=>{const cache=await caches.open(CACHE);try{const response=await fetch(req);if(response.ok&&!response.redirected)event.waitUntil(keepPage(cache,HOME,response.clone()).catch(()=>{}));return response}catch{return await cache.match(HOME)||await cache.match(SHELL)||Response.error()}})());
 }else if(req.mode==='navigate'&&!url.search&&(url.pathname===new URL(MAKER).pathname||url.pathname===new URL('sheet-maker',ROOT).pathname)){event.respondWith((async()=>{const cache=await caches.open(CACHE);try{const response=await fetch(req,{cache:'no-cache'});if(response.ok&&response.headers.get('content-type')?.includes('text/html'))await cache.put(MAKER,response.clone()).catch(()=>{});return response;}catch{return await cache.match(MAKER)||new Response('시트 메이커를 처음 열려면 인터넷에 연결해 주세요.',{status:503,headers:{'Content-Type':'text/plain; charset=utf-8'}})}})());
 }else if(req.mode==='navigate'&&(!url.search||url.search==='?v=1')&&(url.pathname===new URL(TEMPLATES).pathname||url.pathname===new URL('wiki-templates',ROOT).pathname)){
  event.respondWith((async()=>{const cache=await caches.open(CACHE);try{const response=await fetch(req,{cache:'no-cache'});if(response.ok&&response.headers.get('content-type')?.includes('text/html'))await cache.put(TEMPLATES,response.clone()).catch(()=>{});return response;}catch{return await cache.match(TEMPLATES)||new Response('템플릿을 처음 열려면 인터넷에 연결해 주세요.',{status:503,headers:{'Content-Type':'text/plain; charset=utf-8'}})}})());
 }else if(STATIC.includes(url.href))event.respondWith((async()=>{
  const cache=await caches.open(CACHE);try{const response=await fetch(req);if(response.ok)await cache.put(req,response.clone()).catch(()=>{});return response}catch{return await cache.match(req)||Response.error()}
 })());
});
