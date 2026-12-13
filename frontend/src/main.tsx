import {Dashboard,CatalogSettings} from './dashboard';
import {api} from './request';
import React, {useEffect, useState} from 'react';
import {createRoot} from 'react-dom/client';

import {Label} from './components/ui/label';
import '@fontsource/inter/latin-400.css';
import './style.css';

type Member = {id:number; first_name:string; last_name:string; relationship:string; dob:string; blood_type:string; access:"ro"|"rw"};
type Screen = 'loading'|'setup'|'login'|'home'|'settings'|'error';
function Field({name,label,type='text',required=true}:{name:string;label:string;type?:string;required?:boolean}) {
  return <div><Label htmlFor={name}>{label}</Label><input id={name} name={name} type={type} required={required}
    minLength={name==='password'?6:undefined} maxLength={name==='username'?80:type==='password'?256:100}/></div>;
}
type Account = {id:number; username:string; role:'admin'|'user'; home_member_id:number|null; grants?:Record<string,string>};
type Values = Record<string,string>;
const values=(form:HTMLFormElement)=>Object.fromEntries(new FormData(form)) as Values;
const nameOf=(m:Member)=>m.first_name+' '+m.last_name;
const displayDob=(dob:string)=>{const [year,month,day]=dob.split('-');return month&&day&&year?`${month}/${day}/${year}`:dob;};
function MemberFields({member}:{member?:Member}){
  return <>{(['first_name','last_name','relationship'] as const).map((key,i)=><label key={key}>
    {['First name','Last name','Relationship (optional)'][i]}
    <input name={key} defaultValue={member?.[key]} required={i<2} maxLength={100}/>
  </label>)}
    <label>Date of birth<input name="dob" type="date" max={new Date().toISOString().slice(0,10)} defaultValue={member?.dob??''}/></label>
    <label>Blood type<select name="blood_type" defaultValue={member?.blood_type??''}><option value="">Not recorded</option>
      {['A+','A-','B+','B-','AB+','AB-','O+','O-'].map(value=><option key={value}>{value}</option>)}</select></label></>;
}
function AccountFields({account,members}:{account?:Account;members:Member[]}){
  const [role,setRole]=useState(account?.role??'user');
  return <>{!account&&<><Field name="username" label="Username"/><Field name="password" label="Password (6 or more characters)" type="password"/>
    <label>Account type<select name="role" value={role} onChange={e=>setRole(e.target.value as Account['role'])}><option value="user">Standard user</option><option value="admin">Administrator</option></select></label></>}
    <label>Linked profile (opens at sign-in)<select name="home" defaultValue={account?.home_member_id??''}><option value="">No linked profile</option>
      {members.map(m=><option value={m.id} key={m.id}>{nameOf(m)}</option>)}</select></label>
    {role==='user'?<fieldset><legend>Profile permissions</legend>{members.map(m=><label key={m.id}>{nameOf(m)}
      <select name={'grant_'+m.id} defaultValue={account?.grants?.[m.id]??''}><option value="">No access</option><option value="ro">Read only</option><option value="rw">Read and write</option></select></label>)}</fieldset>:
      <p>Administrators have access to all profiles.</p>}</>;
}
function App(){
  const [screen,setScreen]=useState<Screen>('loading'), [me,setMe]=useState<Account|null>(null);
  const [members,setMembers]=useState<Member[]>([]),[accounts,setAccounts]=useState<Account[]>([]);
  const [selected,setSelected]=useState<number|null>(null),[editing,setEditing]=useState<number|null>(null),[switching,setSwitching]=useState(false);
  const [error,setError]=useState(''),[notice,setNotice]=useState(''),[busy,setBusy]=useState(false);
  const active=members.find(m=>m.id===selected);
  function clear(){setMembers([]);setAccounts([]);setMe(null);setSelected(null);setEditing(null);setScreen('login');setNotice('');}
  async function load(home=false){
    const user:Account=await api('auth/me');
    const list:Member[]=await api('members');
    setMe(user);setMembers(list);
    setAccounts(user.role==='admin'?await api('admin/users'):[]);
    if(home){setSelected(user.home_member_id);setScreen('home');setEditing(null);}
  }
  function failure(e:unknown){
    if((e as {status?:number}).status===401)clear();
    setError((e as Error).message);
  }
  useEffect(()=>{(async()=>{
    if(!(await api('setup/status')).initialized){setScreen('setup');return;}
    try{await load(true);}catch(e){if((e as {status?:number}).status===401)clear();else throw e;}
  })().catch(e=>{setScreen('error');failure(e);});},[]);
  async function action(fn:()=>Promise<void>){
    setBusy(true);setError('');setNotice('');
    try{await fn();}catch(e){failure(e);}finally{setBusy(false);}
  }
  function form(fn:(v:Values)=>Promise<void>){
    return (e:React.FormEvent<HTMLFormElement>)=>{e.preventDefault();const f=e.currentTarget;const v=values(f);
      void action(async()=>{await fn(v);if(f.isConnected)f.reset();});};
  }
  function open(id:number|null){setSelected(id);setEditing(null);setSwitching(false);setError('');setNotice('');setScreen('home');}
  async function saveAccount(v:Values,a?:Account){
    const grants=Object.fromEntries(Object.entries(v).filter(([k,val])=>k.startsWith('grant_')&&val).map(([k,val])=>[k.slice(6),val]));
    const links={home_member_id:v.home?Number(v.home):null,grants};
    if(a)await api('admin/users/'+a.id+'/links',links);
    else await api('admin/users',{username:v.username,password:v.password,role:v.role,...links});
    await load();setNotice(a?'Login settings saved.':'Login created.');
  }
  return <main><header><img src="/brand.png" alt="FamilyRx"/>
    {me&&<nav><button onClick={()=>open(me.home_member_id)}>My profile</button>
      {<button className="secondary" onClick={()=>{setScreen('settings');setError('');setNotice('');}}>Settings</button>}
      <button className="secondary" onClick={()=>action(async()=>{await api('auth/logout',{});clear();})}>Sign out</button></nav>}</header>
    {error&&<p role="alert">{error}</p>}{notice&&<p role="status">{notice}</p>}
    {screen==='loading'&&<p>Loading…</p>}
    {(screen==='login'||screen==='setup')&&<section><h1>{screen==='setup'?'Create the first administrator':'Sign in'}</h1>
      <form key={screen} onSubmit={form(async v=>{if(screen==='setup'){await api('setup/admin',v);setScreen('login');}else{await api('auth/login',v);await load(true);}})}>
        {screen==='setup'&&<Field name="setup_key" label="Setup key" type="password"/>}<Field name="username" label="Username"/><Field name="password" label="Password" type="password"/>
        <button disabled={busy}>{screen==='setup'?'Create administrator':'Sign in'}</button></form></section>}
    {screen==='home'&&me&&<>
      {active?<section className="profile-identity"><div><h1>{nameOf(active)}</h1>
          {(active.dob||active.blood_type)&&<p>{active.dob&&<>DOB: {displayDob(active.dob)}</>}{active.dob&&active.blood_type&&' · '}{active.blood_type&&<>Blood type: {active.blood_type}</>}</p>}
          {active.relationship&&<p>Relationship: {active.relationship}</p>}</div>
          {members.length>1&&<div><button className="secondary" aria-expanded={switching} onClick={()=>setSwitching(!switching)}>Switch profiles</button>
            {switching&&<div className="profile-switch-list" aria-label="Accessible profiles">{members.filter(m=>m.id!==selected).map(m=><button className="secondary" key={m.id} onClick={()=>open(m.id)}>{nameOf(m)}</button>)}</div>}</div>}
        </section>:
        <section><h1>My profile</h1>{me.role==='admin'?<>
          {members.length>0&&<form onSubmit={form(async v=>{await api('admin/users/'+me.id+'/links',{home_member_id:Number(v.home)});await load(true);})}>
            <label>Choose your profile<select name="home" required defaultValue=""><option value="" disabled>Select a profile</option>{members.map(m=><option value={m.id} key={m.id}>{nameOf(m)}</option>)}</select></label>
            <button disabled={busy}>Link to my login</button></form>}
          <p>To create a profile, open Settings.</p></>:<p>Your administrator can link a profile to this login.</p>}</section>}
      {active&&<Dashboard key={active.id} mid={active.id} writable={active.access==="rw"}/>}
</>}
    {screen==='settings'&&me&&<><h1>Settings</h1>{me.role==='admin'&&<CatalogSettings/>}<section><h2>Family profiles</h2>
      {members.map(m=><div key={m.id} className="settings-profile"><strong>{nameOf(m)}</strong>
        {m.access==='rw'&&<><button className="secondary" onClick={()=>setEditing(editing===m.id?null:m.id)}>Edit profile</button>
          {editing===m.id&&<form key={m.id} onSubmit={form(async v=>{await api('members/'+m.id+'/edit',v);await load();setEditing(null);setNotice('Profile saved.');})}>
            <MemberFields member={m}/><button disabled={busy}>Save profile</button><button type="button" className="secondary" onClick={()=>setEditing(null)}>Cancel</button></form>}</>}</div>)}
      {me.role==='admin'&&<details><summary>Add a profile</summary><form onSubmit={form(async v=>{await api('members',v);await load();setNotice('Profile added.');})}><MemberFields/><button disabled={busy}>Add profile</button></form></details>}</section>
      {me.role==='admin'&&<>
      <section><h2>Logins</h2>{accounts.map(a=><details key={a.id}><summary>{a.username} · {a.role==='admin'?'Administrator':'Standard user'}</summary>
        <form key={JSON.stringify(a)+members.length} onSubmit={form(v=>saveAccount(v,a))}><AccountFields account={a} members={members}/><button disabled={busy}>Save login settings</button></form></details>)}
        <details><summary>Add a login</summary><form key={accounts.length} onSubmit={form(v=>saveAccount(v))}><AccountFields members={members}/><button disabled={busy}>Create login</button></form></details>
      </section></>}</>}
  </main>;
}
createRoot(document.getElementById('root')!).render(<App/>);
