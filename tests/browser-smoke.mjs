import {chromium} from 'playwright';
import assert from 'node:assert/strict';
const base='http://127.0.0.1:8765';
for(let i=0;i<30;i++){try{if((await fetch(base)).ok)break;}catch{}await new Promise(r=>setTimeout(r,500));}
const browser=await chromium.launch({headless:true});
const failures=[];
try{
for(const viewport of [{width:390,height:844},{width:1440,height:900}]){
 const context=await browser.newContext({viewport,serviceWorkers:'block'});
 // Never send requests to production services or create live transactions.
 await context.route('**/*',async route=>{const u=new URL(route.request().url());if(u.origin===base||u.protocol==='data:')return route.continue();return route.abort();});
 const page=await context.newPage();
 for(const path of ['index.html','event-flyers.html','logo-design.html','restaurant-design.html','business-promotions.html','store.html','advertise.html','support.html','settings.html','support-tickets.html','admin.html','ad-admin.html','store-admin.html','portfolio-admin.html','rewards-admin.html','analytics-admin.html','activity-admin.html','security-admin.html']){
  const errors=[];const handler=e=>errors.push(e.message);page.on('pageerror',handler);
  try{
   const response=await page.goto(base+'/'+path,{waitUntil:'load',timeout:20000});
   assert.equal(response.status(),200);
   assert.ok(await page.title());
   await page.waitForTimeout(150);
   const width=await page.evaluate(()=>({scroll:document.documentElement.scrollWidth,client:document.documentElement.clientWidth,overflow:[...document.querySelectorAll('body *')].filter(e=>e.getBoundingClientRect().right>document.documentElement.clientWidth+2).slice(0,12).map(e=>({tag:e.tagName,id:e.id,cls:String(e.className),right:Math.round(e.getBoundingClientRect().right),width:Math.round(e.getBoundingClientRect().width)}))}));
   assert.ok(width.scroll<=width.client+2,'Horizontal overflow: '+JSON.stringify(width));
   if(path.endsWith('-admin.html')||path==='admin.html'){
    const menu=page.locator('.ykg-admin-nav summary');
    await menu.click({timeout:3000});
    assert.ok(await page.locator('.ykg-admin-nav nav a').count()>=10);
    assert.ok(await page.locator('.ykg-admin-nav nav').isVisible());
   }
   if(path==='index.html'){
    await page.locator('a[href="#members"]').first().count();
    await page.evaluate(()=>{location.hash='members';});
    const guide=page.locator('.ykg-first-visit summary');
    await guide.click({timeout:3000});
    assert.ok(await page.locator('.ykg-first-visit').evaluate(e=>e.open));
    assert.equal(await page.locator('#brief [name="details"]').count(),1);
   }
   if(path==='store.html'){
    assert.equal(await page.locator('#featured-products').count(),1);
    assert.equal(await page.locator('#featured-section').isVisible(),false);
   }
   // External module imports are deliberately blocked; report their resulting errors separately.
   const unexpected=errors.filter(e=>!/Failed to fetch dynamically imported module|Importing a module script failed/i.test(e));
   assert.deepEqual(unexpected,[]);
   console.log('PASS',viewport.width,path);
  }catch(e){failures.push(viewport.width+' '+path+': '+e.message);}
  finally{page.off('pageerror',handler);}
 }
 await context.close();
}
}finally{await browser.close();}
if(failures.length){console.error(failures.join('\n'));process.exitCode=1;}
