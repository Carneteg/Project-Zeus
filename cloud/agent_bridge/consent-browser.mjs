import { createClient } from '@supabase/supabase-js';
import { checkConsent, checkReturn } from './consent-model.mjs';
const by=id=>document.getElementById(id),config=JSON.parse(by('config').textContent);
const authId=new URL(location.href).searchParams.get('authorization_id');
const supabase=createClient(config.supabaseUrl,config.publishableKey,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
const msg=text=>{by('message').textContent=text;};let pending=null;
const error=()=>msg('Anslutningen nekades eller kunde inte verifieras. Inga ytterligare försök görs automatiskt.');
if(!authId||! /^[A-Za-z0-9_-]{1,128}$/.test(authId)){by('login').hidden=true;error();}
by('login').addEventListener('submit',async e=>{
 e.preventDefault();const button=by('login').querySelector('button');button.disabled=true;
 try {
  const {data,error:err}=await supabase.auth.signInWithPassword({email:by('email').value,password:by('password').value});by('password').value='';if(err)throw err;
  const user=await supabase.auth.getUser();if(user.error||user.data.user?.id!==config.owner||data.user?.id!==config.owner)throw new Error('denied');
  const details=await supabase.auth.oauth.getAuthorizationDetails(authId);if(details.error)throw details.error;
  // The provider may return only a URL for a previously approved grant.
  // First-use pilot deliberately requires a verifiable fresh consent.
  if(!details.data?.authorization_id)throw new Error('fresh_consent_required');
  pending=checkConsent(details.data,authId,user.data.user.id,config);
  by('client').textContent=pending.role==='chatgpt'?'ChatGPT – neutral testkanal':'Claude – neutral testkanal';by('scope').textContent=`Begärda scopes: ${pending.scopes.join(', ')}`;by('redirect').textContent=`Återgång: ${pending.redirect}`;
  by('login').hidden=true;by('details').hidden=false;msg('Granska innan du godkänner.');
 }catch{by('password').value='';button.disabled=false;error();}
});
async function decide(approve){if(!pending)return;by('approve').disabled=true;by('deny').disabled=true;try{const result=approve?await supabase.auth.oauth.approveAuthorization(authId,{skipBrowserRedirect:true}):await supabase.auth.oauth.denyAuthorization(authId,{skipBrowserRedirect:true});if(result.error)throw result.error;location.assign(checkReturn(result.data?.redirect_url,pending.redirect));}catch{error();}}
by('approve').addEventListener('click',()=>decide(true));by('deny').addEventListener('click',()=>decide(false));
