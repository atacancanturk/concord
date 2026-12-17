'use strict';
const el = id => document.getElementById(id);
const work = el('work');
const modes = {
  REQUIRE_PRIOR_APPROVAL: 'Hold for prior approval',
  REVIEW_EXCESS: 'Review the excess',
  REVIEW_TOTAL: 'Review the full amount'
};
const roles = {buyer1:'Buyer', venue1:'Venue', cashier1:'Cashier'};
const fmt = new Intl.NumberFormat('en-GB',{style:'currency',currency:'TRY'});
const money = n => Number.isSafeInteger(n) ? fmt.format(n/100) : 'Outside display range';
const esc = s => String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;');
const row = (name,value) => '<div class="row"><span>'+esc(name)+'</span><strong>'+esc(value)+'</strong></div>';
let token, actor, path, state;
async function request(url, body) {
  const response = await fetch('/agreements'+url,{
    method: body ? 'POST':'GET',
    headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},
    body:JSON.stringify(body)
  });
  if(!response.ok) throw Error(({
    400:'Check the currency, amount and required fields.',
    401:'Use the current demo access code from the terminal.',
    403:'This action requires another role.',
    404:'This agreement is unavailable to this account.',
    409:'The record changed or the action is no longer available. Refresh before trying again.'
  })[response.status] || 'Check your local connection and try again.');
  const text = await response.text();
  return text ? JSON.parse(text) : null;
}
function field(id,label,value,type='text') {
  return '<label>'+label+'<input required id="'+id+'" type="'+type+'" value="'+value+'"'+
    (type==='number'?' min="0" max="90071992547409" step="0.01"':'')+'></label>';
}
function form(id,fields,label,alt=false) {
  return '<form>'+fields+'<button id="'+id+'" class="'+(alt?'alt':'')+'">'+label+'</button></form>';
}
function terms() {
  const mode = state?.policy?.mode || 'REQUIRE_PRIOR_APPROVAL';
  return field('limit','Limit in TRY',(state?.policy?.limit ?? 50000000)/100,'number')+
    '<label>When the limit is exceeded<select id="mode">'+Object.entries(modes).map(([key,text])=>
      '<option value="'+key+'" '+(key===mode?'selected':'')+'>'+text+'</option>').join('')+'</select></label>';
}
function render() {
  document.body.className='signed';
  el('identity').textContent=roles[actor];
  el('intro').innerHTML='<h1>Company dinner</h1><button class="alt" id="exit">Sign out</button>';
  const s=state;
  if(!s) {
    work.innerHTML='<h2>New agreement with Venue 1</h2>'+form('propose',terms(),'Send proposal');
    return;
  }
  let html='<div class="row"><label>Agreement ID<input readonly id="reference" value="'+s.id+'"></label>'+
    '<button id="refresh" class="alt">Refresh</button></div>';
  if(actor!=='cashier1') {
    html+=row('Revision '+s.revision,s.active?'Agreed':'Awaiting agreement')+
      row(s.active?'Agreed limit':'Proposed limit',money(s.policy.limit))+row('Overrun rule',modes[s.policy.mode])+
      row('Accepted by',s.accepted.map(side=>side==='BUYER'?'Buyer':'Venue').join(' and ')||'Neither party');
    if(s.history.length>1) html+='<details><summary>Earlier proposals</summary>'+
      s.history.slice(0,-1).map(r=>row('Revision '+r.number,money(r.policy.limit)+' · '+modes[r.policy.mode])).join('')+'</details>';
    if(!s.active) {
      const side=actor==='buyer1'?'BUYER':'SUPPLIER';
      html+=s.accepted.includes(side)?'<p id="accepted">Waiting for the other party.</p>':
        form('accept','','Accept revision '+s.revision);
      html+='<h3>Propose a change</h3>'+form('counter',terms(),'Send counteroffer',true);
    }
  }
  if(s.active && !s.lines) {
    if(s.attendance) html+=row('Confirmed attendance',s.attendance+' guests');
    else if(actor==='buyer1') html+=form('confirm',field('count','Guests',200,'number'),'Confirm attendance');
    else html+='<p>Waiting for the buyer to confirm attendance.</p>';
    if(s.attendance && actor==='cashier1') html+=form('open','','Start service');
  }
  if(!s.active && actor==='cashier1') html+='<p>Waiting for the agreement to become active.</p>';
  if(s.lines) html+=service(s);
  work.innerHTML=html;
}
function service(s) {
  let html='<h3>Service</h3>'+row('Effective limit',money(s.limit))+row('Served',money(s.actual));
  const closed=s.drafts.length>0;
  for(const [i,line] of s.lines.entries()) {
    const key=line.item.reference;
    const served=s.fulfilled.includes(key);
    const decided=Object.hasOwn(s.decisions,key);
    html+=row(key+' · '+money(line.item.quantity*line.item.unitMinor),served?'Served':'Held');
    if(line.expires) {
      const notice=s.notices.find(n=>n.reference===key);
      html+=row('Notification',notice?.delivered?'Delivered':notice?.attempts?'Retry pending':'Queued');
      html+=row('Limit request',decided?(s.decisions[key]?'Approved':'Declined'):'Awaiting review');
      html+=row('Projected excess',money(line.excess));
      if(!closed && !decided && line.version===s.version && actor==='buyer1' && Date.parse(line.expires)>Date.now()) {
        html+=form('approve-'+i,'','Approve limit of '+money(line.projected))+form('deny-'+i,'','Decline',true);
      }
      if(!closed && !served && s.decisions[key] && actor==='cashier1') html+=form('serve-'+i,'','Confirm service');
    }
  }
  for(const change of s.corrections)
    html+=row('Correction · '+change.reference,money(change.replacement)+' · '+change.reason);
  if(actor==='cashier1' && !closed) {
    html+='<h3>Record an order</h3><p>Allowed orders count as served. Orders requiring prior approval stay on hold.</p>'+
      form('order',field('key','Order reference',s.lines.length?'extra-'+s.lines.length:'dinner')+
      field('price','Total in TRY',s.lines.length?53000:490000,'number'),'Record order')+
      form('close','','Close and submit draft',true);
  }
  for(const draft of s.drafts) {
    const review=s.reviews[draft.number];
    html+=row('Draft '+draft.number,money(draft.amounts.actual))+row('Within commitment',money(draft.amounts.withinCommitment))+
      row('Under review',money(draft.amounts.pending));
    if(review) html+=row(review.verdict==='DISPUTED'?'Disputed':review.verdict==='ACCEPTED'?'Accepted':'Correction requested',review.reason||'');
  }
  if(closed) {
    const verdict=s.reviews[s.drafts.length]?.verdict;
    if(!verdict && actor==='buyer1') html+=form('agree','','Accept draft')+
        '<form>'+field('reason','Reason','')+'<button id="dispute">Dispute</button><button id="revise" class="alt">Request correction</button></form>';
    if(verdict && verdict!=='ACCEPTED' && actor==='cashier1')
      html+=form('correct',field('ref','Order reference','')+field('amount','Corrected total in TRY','','number')+
         field('note','Correction reason',''),'Record correction')+form('close','','Submit revised draft');
  }
  return html;
}
function minor(id) {
  const value=el(id).value;
  if(!/^\d+(\.\d{1,2})?$/.test(value)) throw Error('Enter a TRY amount with up to two decimal places.');
  const [whole,part='']=value.split('.');
  const result=Number(whole+part.padEnd(2,'0'));
  if(!Number.isSafeInteger(result)) throw Error('Amount is too large.');
  return result;
}
async function dispatch(id) {
  if(id==='enter') {
    token=el('token').value.trim();
    actor=token.split('.')[0];
    const booking=el('booking').value.trim();
    if(!Object.hasOwn(roles,actor)) throw Error('Use a demo access code from the terminal.');
    if(!booking && actor!=='buyer1') throw Error('Enter the agreement ID shared by the buyer.');
    if(booking && !/^[a-f0-9-]{36}$/.test(booking)) throw Error('Check the agreement ID.');
    path=booking?'/'+booking:'';
  } else if(id==='propose' || id==='counter') {
    const fields={currency:'TRY',limit:minor('limit'),mode:el('mode').value};
    if(id==='propose') path='/'+(await request('',{...fields,supplier:'venue1'})).id;
    else await request(path+'/revisions',{...fields,expected:state.revision});
  } else if(id!=='refresh') {
    const send=(suffix,body={})=>request(path+'/'+suffix,body);
    switch(id) {
      case 'accept': await send('revisions/'+state.revision+'/acceptances'); break;
      case 'confirm': await send('attendance',{count:Number(el('count').value)}); break;
      case 'open': await send('session'); break;
      case 'order': await send('orders',{reference:el('key').value,quantity:1,unitMinor:minor('price'),alreadyServed:false}); break;
      case 'close': await send('drafts'); break;
      case 'correct': await send('corrections',{reference:el('ref').value,replacement:minor('amount'),reason:el('note').value}); break;
      case 'agree': case 'dispute': case 'revise':
        await send('reviews',{number:state.drafts.length,reason:id==='agree'?'':el('reason').value,
          verdict:{agree:'ACCEPTED',dispute:'DISPUTED',revise:'CORRECTION_REQUESTED'}[id]}); break;
      default: {
        const [action,index]=id.split('-');
        const line=state.lines[index], reference=line.item.reference;
        if(action==='serve') await send('orders/'+reference+'/fulfillment');
        else await send('decisions',{reference,revision:state.revision,version:line.version,approve:action==='approve'});
      }
    }
  }
  state=path?await request(path):null;
  render();
}
async function run(id) {
  el('error').textContent='';
  const buttons=document.querySelectorAll('button');
  buttons.forEach(b=>b.disabled=true);
  try { await dispatch(id); }
  catch(e) { el('error').textContent=e.message; el('error').scrollIntoView({block:'center'}); }
  finally { buttons.forEach(b=>b.disabled=false); }
}
document.addEventListener('submit',event=>{event.preventDefault(); run(event.submitter.id);});
document.addEventListener('click',event=>{
  if(event.target.id==='exit') location.reload();
  if(event.target.id==='refresh') run('refresh');
});
