"use client";
import { useEffect, useState, type FormEvent } from "react";
import Link from "next/link";
import { publishAuth } from "./CoveAuthState";

const url=process.env.NEXT_PUBLIC_SUPABASE_URL;
const key=process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
const configured=Boolean(url&&key);
async function authRequest(path:string,body?:object,token?:string){
 const response=await fetch(`${url}/auth/v1/${path}`,{method:body?"POST":"GET",headers:{apikey:key!,"Content-Type":"application/json",...(token?{Authorization:`Bearer ${token}`}:{})},...(body?{body:JSON.stringify(body)}:{})});
 if(!response.ok){const error=await response.json().catch(()=>({}));throw new Error(error.code||`http_${response.status}`)}
 return response.status===204?null:response.json();
}
const sessionKey="cove-auth-session";
let pendingSignIn:Promise<{token:string;email:string}|null>|null=null;
export function resumeSession(){
 if(pendingSignIn)return pendingSignIn;
 const params=new URLSearchParams(window.location.search), fragment=new URLSearchParams(window.location.hash.slice(1));
 const authCode=params.get("code"), failure=params.get("error")||fragment.get("error"), implicitToken=fragment.get("access_token"), verifier=sessionStorage.getItem("cove-oauth-verifier");
 if(authCode||failure||implicitToken){window.history.replaceState({},"",window.location.pathname);sessionStorage.removeItem("cove-oauth-verifier")}
 pendingSignIn=(async()=>{
  if(failure)throw new Error(params.get("error_code")||fragment.get("error_code")||failure);
  let session;
  if(authCode){if(!verifier)throw new Error("missing_verifier");session=await authRequest("token?grant_type=pkce",{auth_code:authCode,code_verifier:verifier})}
  else if(implicitToken)session={access_token:implicitToken};
  else{try{session=JSON.parse(sessionStorage.getItem(sessionKey)||"null")}catch{session=null}}
  if(!session?.access_token)return null;
  const user=await authRequest("user",undefined,session.access_token);
  if(!user?.email)throw new Error("invalid_session");
  sessionStorage.setItem(sessionKey,JSON.stringify({access_token:session.access_token}));
  publishAuth(user.email);
  return {token:session.access_token as string,email:user.email as string};
 })();return pendingSignIn;
}
export function CoveSignIn(){
 const [email,setEmail]=useState("");const [code,setCode]=useState("");const [sent,setSent]=useState(false);const [busy,setBusy]=useState(false);const [message,setMessage]=useState("");const [signedIn,setSignedIn]=useState<string|null>(null);
 const [token,setToken]=useState<string|null>(null);
 useEffect(()=>{
 let live=true;setBusy(true);
 resumeSession().then(session=>{if(live&&session){setToken(session.token);setSignedIn(session.email);setMessage("You’re signed in.")}}).catch(error=>{sessionStorage.removeItem(sessionKey);publishAuth(null);if(live)setMessage(error.message==="missing_verifier"?"This sign-in attempt expired. Please start again in this tab.":`Sign-in could not complete (${error.message}). Please try again.`)}).finally(()=>{if(live)setBusy(false)});
 return()=>{live=false};
 },[]);
 async function socialSignIn(provider:"google"|"github"){
 if(!configured||busy)return;pendingSignIn=null;setBusy(true);setMessage("");
 try{const bytes=crypto.getRandomValues(new Uint8Array(32));const encode=(b:Uint8Array)=>btoa(String.fromCharCode(...b)).replace(/\+/g,"-").replace(/\//g,"_").replace(/=+$/,"");const verifier=encode(bytes);const digest=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(verifier));sessionStorage.setItem("cove-oauth-verifier",verifier);const destination=new URL(`${url}/auth/v1/authorize`);destination.searchParams.set("provider",provider);destination.searchParams.set("redirect_to",`${window.location.origin}/signin/`);destination.searchParams.set("code_challenge",encode(new Uint8Array(digest)));destination.searchParams.set("code_challenge_method","s256");window.location.assign(destination.toString())}catch{setMessage("Unable to open sign-in. Please try again.");setBusy(false)}
 }
 async function submit(event:FormEvent){event.preventDefault();if(!configured||busy)return;setBusy(true);setMessage("");try{if(sent){const session=await authRequest("verify",{email,token:code,type:"email"});if(!session?.access_token)throw new Error("No verified session");const user=await authRequest("user",undefined,session.access_token);if(!user?.email)throw new Error("No verified user");sessionStorage.setItem(sessionKey,JSON.stringify({access_token:session.access_token}));pendingSignIn=null;publishAuth(user.email);setToken(session.access_token);setSignedIn(user.email);setCode("");setMessage("You’re signed in.")}else{await authRequest("otp",{email,create_user:true});setSent(true);setMessage("Check your email for your sign-in code.")}}catch(error){const code=error instanceof Error?error.message:"";setMessage(code==="over_email_send_rate_limit"?"Too many code requests. Please wait before requesting another.":code==="unexpected_failure"||code==="http_500"?"Email delivery is unavailable. Cove’s email service needs its sender connection corrected.":sent?"We couldn’t verify that code. Check it and try again, or request a new one.":"We couldn’t send your code. Please try again shortly.")}finally{setBusy(false)}}
 async function signOut(){if(!token)return;setBusy(true);try{await authRequest("logout",{},token);sessionStorage.removeItem(sessionKey);pendingSignIn=null;publishAuth(null);setSignedIn(null);setToken(null);setSent(false);setEmail("");setMessage("You’re signed out.")}catch{setMessage("We couldn’t sign you out. Please try again.")}finally{setBusy(false)}}
 if(signedIn)return <div className="auth-session"><h2>Welcome to Cove.</h2><p>Signed in as {signedIn}</p><Link className="signin-download" href="/download/">Explore Cove for your computer →</Link><button className="auth-back" disabled={busy} onClick={signOut}>Sign out</button><p role="status">{message}</p></div>;
 return <form className="auth-form" onSubmit={submit}><h2>{sent?"Check your inbox":"Sign in to Cove"}</h2><p>{sent?`Enter the code sent to ${email}.`:"Use your email to sign in or create your Cove account."}</p><label htmlFor="cove-email">Email address</label><input id="cove-email" type="email" autoComplete="email" required maxLength={254} disabled={busy||sent||!configured} value={email} onChange={e=>setEmail(e.target.value)} placeholder="you@example.com"/>{sent&&<><label htmlFor="cove-code">Email code</label><input id="cove-code" inputMode="numeric" autoComplete="one-time-code" pattern="[0-9]{6,10}" maxLength={10} required value={code} onChange={e=>setCode(e.target.value)} disabled={busy}/></>}<button className="signin-download" disabled={!configured||busy}>{busy?"Please wait…":sent?"Verify and sign in":"Continue with email"}</button>{sent&&<button type="button" className="auth-back" disabled={busy} onClick={()=>{setSent(false);setCode("");setMessage("")}}>Use another email or request a new code</button>}{!sent&&<><div className="auth-divider">or continue with</div><div className="social-signin"><button type="button" disabled={!configured||busy} onClick={()=>socialSignIn("google")}><svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><path fill="#4285F4" d="M21.6 12.2c0-.7-.1-1.5-.2-2.2H12v4.2h5.4a4.6 4.6 0 0 1-2 3v2.5h3.3c1.9-1.8 2.9-4.3 2.9-7.5Z"/><path fill="#34A853" d="M12 22c2.7 0 5-.9 6.7-2.4l-3.3-2.5c-.9.6-2 .9-3.4.9-2.6 0-4.9-1.8-5.7-4.1H2.9v2.6A10 10 0 0 0 12 22Z"/><path fill="#FBBC05" d="M6.3 13.9a6 6 0 0 1 0-3.8V7.5H2.9a10 10 0 0 0 0 9l3.4-2.6Z"/><path fill="#EA4335" d="M12 6c1.5 0 2.8.5 3.9 1.5L18.8 4A10 10 0 0 0 2.9 7.5l3.4 2.6A6 6 0 0 1 12 6Z"/></svg> Continue with Google</button><button type="button" disabled={!configured||busy} onClick={()=>socialSignIn("github")}><svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M12 .5a12 12 0 0 0-3.8 23.4c.6.1.8-.3.8-.6v-2.1c-3.3.7-4-1.4-4-1.4-.5-1.4-1.3-1.8-1.3-1.8-1.1-.8.1-.8.1-.8 1.2.1 1.8 1.2 1.8 1.2 1.1 1.8 2.8 1.3 3.5 1 .1-.8.4-1.3.8-1.6-2.7-.3-5.5-1.3-5.5-6A4.7 4.7 0 0 1 5.6 8.5c-.1-.3-.5-1.6.1-3.3 0 0 1-.3 3.3 1.2a11.4 11.4 0 0 1 6 0c2.3-1.5 3.3-1.2 3.3-1.2.6 1.7.2 3 .1 3.3a4.7 4.7 0 0 1 1.2 3.3c0 4.7-2.8 5.7-5.5 6 .4.4.8 1.1.8 2.2v3.3c0 .3.2.7.8.6A12 12 0 0 0 12 .5Z"/></svg> Continue with GitHub</button></div></>}<div className="auth-status" role="status">{!configured?"Email sign-in is awaiting service connection.":message}</div><small>Your email is sent to Cove’s authentication provider to verify your identity. <Link href="/security/">Privacy & services</Link></small></form>
}
