import React, {useEffect, useState} from 'react';
import {createRoot} from 'react-dom/client';
import {UsersRound} from 'lucide-react';
import {Label} from './components/ui/label';
import '@fontsource/inter/latin-400.css';
import './style.css';

type Member = {id:number; first_name:string; last_name:string; relationship:string};
type Screen = 'loading'|'setup'|'login'|'profiles'|'error';
async function api(path:string, body?: Record<string,string>) {
  const res = await fetch('/api/v1/'+path, body ? {
    method:'POST', headers:{'Content-Type':'application/json','X-FamilyRx-Request':'1'},
    body:JSON.stringify(body)
  } : {cache:'no-store'});
  if (!res.ok) {
    const detail = (await res.json()).detail;
    throw Object.assign(new Error(typeof detail==='string'?detail:'Check the entered values.'),{status:res.status});
  }
  return res.json();
}
function Field({name,label,type='text',required=true}:{name:string;label:string;type?:string;required?:boolean}) {
  return <div><Label htmlFor={name}>{label}</Label><input id={name} name={name} type={type} required={required}
    minLength={name==='password'?12:undefined} maxLength={name==='username'?80:type==='password'?256:100}/></div>;
}
function App(){
  const [screen,setScreen]=useState<Screen>('loading');
  const [members,setMembers]=useState<Member[]>([]);
  const [error,setError]=useState(''),[busy,setBusy]=useState(false);
  async function refresh(){
    setMembers(await api('members')); setScreen('profiles');
  }
  useEffect(()=>{(async()=>{
    if(!(await api('setup/status')).initialized){setScreen('setup');return;}
    try{await refresh();}catch(e){if((e as {status:number}).status===401)setScreen('login');else throw e;}
  })().catch(()=>{setScreen('error');setError('Unable to connect. Reload to retry.');});},[]);
  async function submit(e:React.FormEvent<HTMLFormElement>){
    e.preventDefault(); const form=e.currentTarget;
    const data=Object.fromEntries(new FormData(form)) as Record<string,string>;
    setBusy(true);setError('');
    try{
      if(screen==='setup'){await api('setup/admin',data);form.reset();setScreen('login');}
      else if(screen==='login'){await api('auth/login',data);await refresh();}
      else {await api('members',data);form.reset();await refresh();}
    }catch(e){if((e as {status:number}).status===401){setMembers([]);setScreen('login');}setError((e as Error).message);}
    finally{setBusy(false);}
  }
  async function logout(){try{await api('auth/logout',{});setMembers([]);setScreen('login');setError('');}catch{setError('Sign-out failed. Retry.');}}
  return <main><header><img src="/brand.png" alt="FamilyRx — Your family’s health. Organized."/>{screen==='profiles'&&<button className="secondary" onClick={logout}>Sign out</button>}</header>
    {error&&<p role="alert">{error}</p>}
    {screen==='loading'?<p>Loading…</p>:screen==='profiles'?<>
      <h1><UsersRound aria-hidden/> Family profiles</h1>
      {members.length?<ul>{members.map(m=><li key={m.id}><strong>{m.first_name} {m.last_name}</strong>{m.relationship&&<small>{m.relationship}</small>}</li>)}</ul>:<p>No profiles yet.</p>}
      <section><h2>Add a profile</h2><form onSubmit={submit}><Field name="first_name" label="First name"/><Field name="last_name" label="Last name"/><Field name="relationship" label="Relationship (optional)" required={false}/><button disabled={busy}>Add profile</button></form></section></>:
      (screen==='login'||screen==='setup')&&<section><h1>{screen==='setup'?'Create the first administrator':'Sign in'}</h1><form key={screen} onSubmit={submit}>
      {screen==='setup'&&<Field name="setup_key" label="Setup key" type="password"/>}<Field name="username" label="Username"/><Field name="password" label={screen==='setup'?'Password (at least 12 characters)':'Password'} type="password"/><button disabled={busy}>{screen==='setup'?'Create administrator':'Sign in'}</button></form></section>}</main>;
}
createRoot(document.getElementById('root')!).render(<App/>);
