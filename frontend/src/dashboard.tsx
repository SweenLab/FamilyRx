import React,{useEffect,useRef,useState} from 'react';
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
const sectionsUI: Record<string, [string, string]> = {
  medications: ['medication', 'Medical information'],
  conditions: ['condition', 'Medical information'],
  allergies: ['allergy or intolerance', 'Medical information'],
  precautions: ['precaution', 'Medical information'],
  history: ['medical event', 'Medical information'],
  devices: ['device', 'Medical information'],
  accessibility: ['accessibility need', 'Medical information'],
  providers: ['provider', 'Care team and contacts'],
  pharmacies: ['pharmacy', 'Care team and contacts'],
  hospitals: ['hospital', 'Care team and contacts'],
  contacts: ['emergency contact', 'Care team and contacts'],
  insurance: ['insurance policy', 'Planning and notes'],
  directives: ['directive', 'Planning and notes'],
  notes: ['note', 'Planning and notes'],
};

type SectionView = {key:string; mode:'list'|'add'|'edit'; row?:Row};
export function Dashboard({mid,writable}:{mid:number;writable:boolean}){
  const [data,setData]=useState<DashboardData|null>(null);
  const [view,setView]=useState<SectionView|null>(null);
  const [error,setError]=useState(''),[notice,setNotice]=useState('');
  const heading=useRef<HTMLHeadingElement>(null);
  const opener=useRef<HTMLButtonElement|null>(null);
  const path='members/'+mid+'/dashboard';
  useEffect(()=>{
    let live=true;
    api(path).then(result=>{if(live)setData(result);}).catch(e=>{if(live)setError(e.message);});
    return()=>{live=false;};
  },[path]);
  useEffect(()=>{
    if(view)heading.current?.focus();
    else opener.current?.focus();
  },[view]);
  const section=data?.sections.find(s=>s.key===view?.key);
  function open(event:React.MouseEvent<HTMLButtonElement>,key:string,mode:'list'|'add'){
    opener.current=event.currentTarget;
    setNotice('');
    setView({key,mode});
  }
  return <section className="medical-dashboard" aria-label="Medical dashboard">
    <h2>Medical dashboard</h2>
    {error&&<p role="alert">{error}</p>}
    {!data&&!error&&<p>Loading records…</p>}
    {data&&!view&&Array.from(new Set(data.sections.map(s=>sectionsUI[s.key][1]))).map(group=>
      <div className="dashboard-group" key={group}><h3>{group}</h3>
        <div className="section-grid">{data.sections.filter(s=>sectionsUI[s.key][1]===group).map(s=>
          <article className="section-card" key={s.key} aria-label={s.title}>
            <div className="card-title"><h4>{s.title}</h4><span aria-label={s.items.length+' records'}>{s.items.length}</span></div>
            {s.items.length>0?<ul className="record-preview">{s.items.slice(0,2).map(r=><li key={r.id}>{r.label}{r.status?' · '+r.status:''}</li>)}</ul>:
              <p className="empty-section">No entries recorded</p>}
            <div className="card-actions">
              {writable&&<button onClick={e=>open(e,s.key,'add')}>Add {sectionsUI[s.key][0]}</button>}
              <button className="secondary" aria-label={'View '+s.title.toLowerCase()} onClick={e=>open(e,s.key,'list')}>View</button>
            </div>
          </article>)}</div></div>)}
    {view&&section&&data&&<div className="section-detail">
      <button className="secondary" onClick={()=>{setView(null);setNotice('');}}>Back to dashboard</button>
      <h3 tabIndex={-1} ref={heading}>{view.mode==='list'?section.title:(view.mode==='add'?'Add ':'Edit ')+sectionsUI[section.key][0]}</h3>
      <p role="status">{notice}</p>
      {view.mode==='list'?<>
        {writable&&<button onClick={()=>{setNotice('');setView({key:section.key,mode:'add'});}}>Add {sectionsUI[section.key][0]}</button>}
        {section.items.length===0?<p>No entries recorded.</p>:<ul>{section.items.map(r=><li key={r.id}>
          <strong>{r.label}</strong>{r.catalog_code&&<small>{r.catalog_code}</small>}
          <dl>{Object.entries(section.fields).filter(([f])=>r[f]).map(([f,label])=><div key={f}><dt>{label}</dt><dd>{r[f]}</dd></div>)}</dl>
          {writable&&<button className="secondary" onClick={()=>{setNotice('');setView({key:section.key,mode:'edit',row:r});}}>Edit entry</button>}
        </li>)}</ul>}</>:
        <Editor key={section.key+':'+view.row?.id} section={section} options={data.options} row={view.row}
          cancel={()=>setView(null)} onSave={async payload=>{
            await api(path+'/'+section.key,payload);
            setData(await api(path));setNotice('Entry saved.');setView({key:section.key,mode:'list'});
          }}/>}
    </div>}
  </section>;
}
