import React,{useEffect,useState} from 'react';
import {api} from './request';
type Row={id:number;version:number;label:string;catalog_code:string;[field:string]:number|string};
type Section={key:string;title:string;label:string;fields:Record<string,string>;items:Row[]};
type DashboardData={sections:Section[];options:Record<string,string[]>};
type Sources=Record<string,{state:string;count:number}>;
const sourceNames:Record<string,string>={rxnorm:'RxNorm medications',icd10cm:'ICD-10-CM conditions',ndc:'FDA package identifiers'};
function useSources(){
  const [sources,set]=useState<Sources>({});
  useEffect(()=>{let live=true;const update=()=>api('catalogs/status').then(s=>{if(live)set(s);}).catch(()=>{});
    void update();const timer=setInterval(update,8000);return()=>{live=false;clearInterval(timer);};},[]);
  return sources;
}
export function CatalogSettings(){
  const sources=useSources(),[notice,setNotice]=useState('');
  return <section><h2>Reference catalogs</h2>{Object.entries(sources).map(([k,v])=><p key={k}>{sourceNames[k]} · {v.state} · {v.count.toLocaleString()} entries</p>)}
    <button onClick={async()=>{try{await api('admin/catalogs/refresh',{});setNotice('Refresh requested.');}catch(e){setNotice((e as Error).message);}}}>Refresh catalogs</button><p role="status">{notice}</p></section>;
}
function Lookup({kind,value,onChange,onPick,label,required=false}:{kind:string;value:string;onChange:(v:string)=>void;onPick:(v:{code:string;label:string})=>void;label:string;required?:boolean}){
  const [matches,setMatches]=useState<{code:string;label:string}[]>([]),[search,setSearch]=useState(false);
  useEffect(()=>{let live=true;setMatches([]);if(!search||value.trim().length<2)return;
    const timer=setTimeout(()=>{api('catalogs/'+kind+'/search',{query:value.slice(0,120)}).then(r=>{if(live)setMatches(r);}).catch(()=>{});},180);
    return()=>{live=false;clearTimeout(timer);};},[value,kind,search]);
  return <div><label>{label}<input value={value} required={required} maxLength={500} autoComplete="off" onChange={e=>{onChange(e.target.value);setSearch(true);}}/></label>
    {matches.length>0&&<ul aria-label={label+' suggestions'}>{matches.map((m,i)=><li key={m.code+i}><button type="button" className="secondary" onClick={()=>{onPick(m);setSearch(false);setMatches([]);}}>{m.label} · {m.code}</button></li>)}</ul>}</div>;
}
function Editor({section,row,options,onSave,cancel}:{section:Section;row?:Row;options:DashboardData['options'];onSave:(payload:object)=>Promise<void>;cancel:()=>void}){
  const [label,setLabel]=useState(row?.label??''),[code,setCode]=useState(row?.catalog_code??''),[busy,setBusy]=useState(false),[error,setError]=useState('');
  const [fields,setFields]=useState<Record<string,string>>(Object.fromEntries(Object.keys(section.fields).map(k=>[k,String(row?.[k]??'')])));
  const update=(k:string,v:string)=>setFields(f=>({...f,[k]:v}));
  const catalog=section.key==='medications'?'rxnorm':section.key==='conditions'?'icd10cm':'';
  const sources=useSources();
  return <form onSubmit={async e=>{e.preventDefault();setBusy(true);setError('');try{await onSave({label,catalog_code:code,fields,id:row?.id,version:row?.version});}catch(err){setError((err as Error).message);}finally{setBusy(false);}}}>
    {catalog?<><Lookup required kind={catalog} label={section.label} value={label} onChange={v=>{setLabel(v);setCode('');}} onPick={m=>{setLabel(m.label);setCode(m.code);}}/>
      <small>{code?sourceNames[catalog]+' · '+code:sources[catalog]?.count?'Type two characters for local suggestions, or enter your own.':(sources[catalog]?.state??'Loading catalog status')+' · Manual entry available.'}</small></>:
      <label>{section.label}<input required maxLength={500} value={label} onChange={e=>setLabel(e.target.value)}/></label>}
    {Object.entries(section.fields).map(([k,title])=>k==='ndc'?<Lookup key={k} kind="ndc" label={title} value={fields[k]} onChange={v=>update(k,v)} onPick={m=>update(k,m.code)}/>:
      <label key={k}>{title}{options[title]?<select value={fields[k]} onChange={e=>update(k,e.target.value)}><option value="">Unspecified</option>{options[title].map(v=><option key={v}>{v}</option>)}</select>:
        <input maxLength={8000} value={fields[k]} onChange={e=>update(k,e.target.value)}/>}</label>)}
    {error&&<p role="alert">{error}</p>}<div><button disabled={busy}>Save entry</button><button className="secondary" type="button" onClick={cancel}>Cancel</button></div>
  </form>;
}
export function Dashboard({mid,writable}:{mid:number;writable:boolean}){
  const [data,setData]=useState<DashboardData|null>(null),[key,choose]=useState('medications'),[edit,setEdit]=useState<number|null>(null),[error,setError]=useState(''),[notice,setNotice]=useState('');
  const path='members/'+mid+'/dashboard';
  useEffect(()=>{let live=true;api(path).then(v=>{if(live)setData(v);}).catch(e=>{if(live)setError(e.message);});return()=>{live=false;};},[path]);
  const section=data?.sections.find(s=>s.key===key);
  return <section aria-label="Medical dashboard"><h2>Medical dashboard</h2>{error&&<p role="alert">{error}</p>}
    {data&&section?<><label>Medical section<select value={key} onChange={e=>{choose(e.target.value);setEdit(null);setNotice('');}}>{data.sections.map(s=><option key={s.key} value={s.key}>{s.title} ({s.items.length})</option>)}</select></label>
    <h3>{section.title}</h3>{edit===null?<>{writable&&<button onClick={()=>{setEdit(0);setNotice('');}}>Add {section.label.toLowerCase()}</button>}
    {section.items.length===0?<p>No entries recorded.</p>:<ul>{section.items.map(r=><li key={r.id}><strong>{r.label}</strong>{r.catalog_code&&<small>{r.catalog_code}</small>}
      <dl>{Object.entries(section.fields).filter(([f])=>r[f]).map(([f,label])=><div key={f}><dt>{label}</dt><dd>{r[f]}</dd></div>)}</dl>
      {writable&&<button className="secondary" onClick={()=>{setEdit(r.id);setNotice('');}}>Edit entry</button>}</li>)}</ul>}</>:
    <Editor key={key+':'+edit} section={section} options={data.options} row={section.items.find(r=>r.id===edit)} cancel={()=>setEdit(null)} onSave={async payload=>{
      await api(path+'/'+key,payload);setData(await api(path));setEdit(null);setNotice('Entry saved.');
    }}/>}<p role="status">{notice}</p></>:!error&&<p>Loading records…</p>}</section>;
}
