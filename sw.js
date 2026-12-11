self.addEventListener('install',()=>self.skipWaiting());self.addEventListener('activate',e=>e.waitUntil(self.clients.claim()));self.addEventListener('fetch',e=>{const r=e.request,u=new URL(r.url);if(r.mode!=='navigate'||r.method!=='GET'||u.origin!==self.location.origin)return;e.respondWith(fetch(r).catch(()=>new Response('<!doctype html><html lang="en"><meta name="viewport" content="width=device-width,initial-scale=1"><title>YKG Offline</title><body style="background:#151515;color:#e8bd65;font:18px system-ui;padding:32px"><h1>YOUNG KING GRAFIXX</h1><p>You are offline. Reconnect to securely access your account, designs and payments.</p><a style="color:white" href="/">Try again</a></body></html>',{headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'}})));});
self.addEventListener('notificationclick',event=>{
 event.notification.close();
 event.waitUntil((async()=>{
  const target=new URL('/?notification=1#members',self.location.origin).href;
  try{
   const windows=await self.clients.matchAll({type:'window',includeUncontrolled:true});
   for(const client of windows){
    if(new URL(client.url).origin!==self.location.origin)continue;
    try{
     await client.focus();
     const navigated=await client.navigate(target);
     if(navigated){await navigated.focus();return;}
    }catch{}
   }
  }catch{}
  if(self.clients.openWindow)await self.clients.openWindow(target);
 })());
});

// Generic notifications avoid exposing customer details on a lock screen.
self.addEventListener('push',event=>{event.waitUntil(self.registration.showNotification('YOUNG KING GRAFIXX',{body:'You have a new account update. Sign in to view it.',tag:'ykg-account-update',renotify:true,data:{url:'/#members'},timestamp:Date.now()}));});
