// Optional browser acceptance test for the local synthetic database.
const {chromium} = require('playwright');
const {createHmac} = require('node:crypto');
const assert = require('node:assert/strict');
(async () => {
  const browser = await chromium.launch({channel:'chrome', headless:true});
  try {
    const page = await browser.newPage({ viewport:{width:1280,height:850} });
    page.setDefaultTimeout(5000);
    const url = 'http://127.0.0.1:' + process.argv[2];
    await page.goto(url);
    await page.screenshot({path:'.build/home.png'});
    async function login(actor, id='') {
      await page.goto(url);
      await page.reload();
      const token = actor+'.'+createHmac('sha256',process.env.CONCORD_SEED).update(actor).digest('hex');
      await page.fill('#token',token);
      await page.fill('#booking',id);
      await page.click('#enter');
    }
    await login('buyer1');
    await page.click('#propose');
    await page.waitForSelector('#accept');
    const id = await page.inputValue('#reference');
    await page.click('#accept');
    await page.waitForSelector('#accepted');
    await login('venue1',id);
    await page.fill('#limit','550000');
    await page.click('#counter');
    await page.getByText('Revision 2',{exact:true}).waitFor();
    await page.click('#accept');
    await page.waitForSelector('#accepted');
    await login('buyer1',id);
    await page.click('#accept');
    await page.click('#confirm');
    await page.getByText('200 guests',{exact:true}).waitFor();
    await login('cashier1',id);
    await page.click('#open');
    await page.click('#order');
    await page.getByText('Served',{exact:true}).waitFor();
    await page.click('#close');
    await page.getByText('Draft 1',{exact:true}).waitFor();
    await login('buyer1',id);
    await page.fill('#reason','Check menu');
    await page.click('#dispute');
    await page.getByText('Disputed',{exact:true}).waitFor();
    await page.setViewportSize({width:390,height:844});
    assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    await page.screenshot({path:'.build/mobile.png',fullPage:true});
    console.log('Passed browser flow.');
  } finally { await browser.close(); }
})().catch(err=>{ console.error(err.message);process.exitCode=1; });
