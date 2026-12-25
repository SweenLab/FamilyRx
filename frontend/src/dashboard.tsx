import React,{useEffect,useRef,useState} from 'react';
import { LayoutDashboard, Menu, Pill, HeartPulse, ShieldAlert, ClipboardList, Phone, ChevronRight } from 'lucide-react';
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
type FormOption={label:string;code:string;strength?:string;route?:string};
type Suggestion=FormOption & {forms?:FormOption[]};
function Lookup({kind,value,onChange,onPick,label,required=false}:{kind:string;value:string;onChange:(v:string)=>void;onPick:(v:Suggestion)=>void;label:string;required?:boolean}){
  const [matches,setMatches]=useState<Suggestion[]>([]),[search,setSearch]=useState(false);
  useEffect(()=>{let live=true;setMatches([]);if(!search||value.trim().length<2)return;
    const timer=setTimeout(()=>{api('catalogs/'+kind+'/search',{query:value.slice(0,120)}).then(r=>{if(live)setMatches(r);}).catch(()=>{});},180);
    return()=>{live=false;clearTimeout(timer);};},[value,kind,search]);
  return <div><label>{label}<input value={value} required={required} maxLength={500} autoComplete="off" onChange={e=>{onChange(e.target.value);setSearch(true);}}/></label>
    {matches.length>0&&<ul aria-label={label+' suggestions'}>{matches.map((m,i)=><li key={m.code+i}><button type="button" className="secondary" onClick={()=>{onPick(m);setSearch(false);setMatches([]);}}>{m.label}{kind==='ndc'&&' · '+m.code}</button></li>)}</ul>}</div>;
}
// Multi-select fields use JSON arrays in existing text columns. Legacy text stays one selection.
function multiValues(value:string):string[]{
  if(!value)return [];
  try{
    const parsed:unknown=JSON.parse(value);
    if(Array.isArray(parsed)&&parsed.every(v=>typeof v==='string'))return Array.from(new Set(parsed));
  }catch{}
  return [value];
}
function multiText(value:string){return multiValues(value).join('; ');}
function Editor({section,row,options,sections,onSave,cancel}:{sections:Section[];section:Section;row?:Row;options:DashboardData['options'];onSave:(payload:object)=>Promise<void>;cancel:()=>void}){
  const [label,setLabel]=useState(row?.label??''),[code,setCode]=useState(row?.catalog_code??''),[busy,setBusy]=useState(false),[error,setError]=useState('');
  const [fields,setFields]=useState<Record<string,string>>(Object.fromEntries(Object.keys(section.fields).map(k=>[k,String(row?.[k]??(!row&&['medications','conditions'].includes(section.key)&&k==='status'?'Active':''))])));
  const [formOptions,setFormOptions]=useState<FormOption[]>([]);
  const [customForm,setCustomForm]=useState(false);
  useEffect(()=>{
    if(section.key!=='medications'||!row)return;
    let live=true;
    const matchQuery=row.label.replace(/\((\d+) hr\)/ig,'$1 hr');
    api('catalogs/rxnorm/search',{query:matchQuery.slice(0,120)}).then((matches:Suggestion[])=>{
      const forms=matches.find(m=>m.label===row.label)?.forms;
      if(live&&forms){setFormOptions(forms);setCustomForm(Boolean(row.form&&!forms.some(f=>f.label===row.form)));}
    }).catch(()=>{});
    return()=>{live=false;};
  },[row,section.key]);
  const profileChoices:Record<string,{key:string;title:string;prompt:string}>=section.key==='conditions'?{
    provider:{key:'providers',title:'Care providers',prompt:'a managing provider'}
  }:section.key==='medications'?{
    prescriber:{key:'providers',title:'Care providers',prompt:'a prescriber'},
    pharmacy:{key:'pharmacies',title:'Pharmacies',prompt:'a pharmacy'}
  }:{};
  const selectedIndications=multiValues(fields.indication??'');
  const conditionNames=Array.from(new Set(sections.find(s=>s.key==='conditions')?.items.map(r=>r.label)??[]));
  const indicationChoices=Array.from(new Set([...conditionNames,...multiValues(String(row?.indication??'')),...selectedIndications]));
  const [customReaction,setCustomReaction]=useState('');
  const selectedReactions=multiValues(fields.reaction??'');
  const reactionChoices=Array.from(new Set(['Rash','Hives','Itching','Swelling','Nausea','Vomiting','Diarrhea','Abdominal pain','Dizziness','Headache','Wheezing','Shortness of breath','Anaphylaxis',...multiValues(String(row?.reaction??'')),...selectedReactions]));
  const specialties=['Primary care','Family medicine','Internal medicine','Pediatrics','Allergy and immunology','Anesthesiology','Cardiology','Dentistry','Dermatology','Emergency medicine','Endocrinology','Gastroenterology','General surgery','Geriatrics','Hematology','Infectious disease','Nephrology','Neurology','Neurosurgery','Obstetrics and gynecology','Oncology','Ophthalmology','Optometry','Orthopedics','Otolaryngology (ENT)','Pain medicine','Physical medicine and rehabilitation','Physical therapy','Podiatry','Psychiatry','Psychology','Pulmonology','Rheumatology','Sleep medicine','Sports medicine','Urology'];
  const [customSpecialty,setCustomSpecialty]=useState(Boolean(row?.specialty&&!specialties.includes(String(row.specialty))));
  const relationships=['Spouse','Partner','Parent','Child','Sibling','Grandparent','Grandchild','Aunt / Uncle','Cousin','Niece / Nephew','Friend','Neighbor','Caregiver','Guardian'];
  const [customRelationship,setCustomRelationship]=useState(Boolean(row?.relationship&&!relationships.includes(String(row.relationship))));
  const frequencies=['Once a day','Twice a day','As needed'];
  const [customFrequency,setCustomFrequency]=useState(Boolean(row?.frequency&&!frequencies.includes(String(row.frequency))));
  const routes=['Oral','Injection — unspecified','Subcutaneous injection','Intramuscular injection','Intravenous','Inhalation','Topical','Transdermal','Sublingual','Buccal','Intranasal','Ophthalmic (eye)','Otic (ear)','Rectal','Vaginal','Feeding tube','Intradermal'];
  const [customRoute,setCustomRoute]=useState(Boolean(row?.route&&!routes.includes(String(row.route))));
  const [automaticRoute,setAutomaticRoute]=useState(''),[catalogRoute,setCatalogRoute]=useState('');
  const doseChoices=['1/4','1/2','1','2','3','4','5'];
  const [customDose,setCustomDose]=useState(Boolean(row?.dose&&!doseChoices.includes(String(row.dose))));
  const orderedFields=Object.entries(section.fields).filter(([key])=>!(section.key==='allergies'&&key==='status'));
  if(section.key==='providers'){
    const practiceIndex=orderedFields.findIndex(([key])=>key==='practice_name');
    const [practiceField]=orderedFields.splice(practiceIndex,1);
    orderedFields.splice(orderedFields.findIndex(([key])=>key==='specialty')+1,0,practiceField);
  }
  if(section.key==='medications'){
    const timingIndex=orderedFields.findIndex(([key])=>key==='timing');
    if(timingIndex>=0){
      const [timingField]=orderedFields.splice(timingIndex,1);
      orderedFields.splice(orderedFields.findIndex(([key])=>key==='frequency')+1,0,timingField);
    }
    const formIndex=orderedFields.findIndex(([key])=>key==='form');
    const [formField]=orderedFields.splice(formIndex,1);
    orderedFields.splice(orderedFields.findIndex(([key])=>key==='dose')+1,0,formField);
  }
  const liquidMedication=section.key==='medications'&&/\b(solution|suspension|syrup|elixir|liquid|drops)\b/i.test(label+' '+fields.form);
  const matchingForms=formOptions.filter(f=>!f.strength||f.strength===fields.strength);
  const update=(k:string,v:string)=>setFields(f=>({...f,[k]:v}));
  // Only a selected product supplies route metadata. Preserve manual/recorded
  // values, and clear a previous automatic value when the selection is invalidated.
  const selectCatalogRoute=(route?:string)=>{
    const next=route&&routes.includes(route)?route:'';
    setCatalogRoute(next);
    if(!fields.route||(automaticRoute&&fields.route===automaticRoute)){
      update('route',next);setAutomaticRoute(next);setCustomRoute(false);
    }else setAutomaticRoute('');
  };
  const catalog=section.key==='medications'?'rxnorm':section.key==='conditions'?'icd10cm':'';
  const sources=useSources();
  return <form onSubmit={async e=>{e.preventDefault();setBusy(true);setError('');try{await onSave({label,catalog_code:code,fields,id:row?.id,version:row?.version});}catch(err){setError((err as Error).message);}finally{setBusy(false);}}}>
    {catalog?<><Lookup required kind={catalog} label={section.label} value={label} onChange={v=>{setLabel(v);setCode('');if(catalog==='rxnorm')selectCatalogRoute();if(formOptions.length){update('form','');setFormOptions([]);setCustomForm(false);}}} onPick={m=>{
        setLabel(m.label);setCode(m.code);setFormOptions(m.forms??[]);setCustomForm(false);
        if(catalog==='rxnorm'){
          setFields(f=>({...f,form:'',strength:''}));
          selectCatalogRoute(m.code&&!m.forms?.length?m.route:undefined);
        }
      }}/>
      <small>{code?(catalog==='rxnorm'?'Selected from RxNorm':'Selected condition'):sources[catalog]?.count?'Type two characters for local suggestions, or enter your own.':(sources[catalog]?.state??'Loading catalog status')+' · Manual entry available.'}</small></>:
      <label>{section.label}<input required maxLength={500} value={label} onChange={e=>setLabel(e.target.value)}/></label>}
    {orderedFields.map(([k,title])=>k==='relationship'&&section.key==='contacts'?<div key={k}>
      <label htmlFor="contact-relationship">Relationship</label>
      <select id="contact-relationship" value={customRelationship?'other':fields.relationship} onChange={e=>{
        const value=e.target.value;setCustomRelationship(value==='other');update('relationship',value==='other'?'':value);
      }}><option value="">Choose a relationship (optional)</option>
        {relationships.map(value=><option key={value}>{value}</option>)}
        <option value="other">Other / enter my own</option>
      </select>
      {customRelationship&&<label>Custom relationship<input maxLength={8000} value={fields.relationship} onChange={e=>update('relationship',e.target.value)}/></label>}
    </div>:k==='specialty' &&section.key==='providers'?<div key={k}>
      <label htmlFor="provider-specialty">Specialty</label>
      <select id="provider-specialty" value={customSpecialty?'other':fields.specialty} onChange={e=>{
        const value=e.target.value;setCustomSpecialty(value==='other');update('specialty',value==='other'?'':value);
      }}><option value="">Choose a specialty (optional)</option>
        {specialties.map(value=><option key={value}>{value}</option>)}
        <option value="other">Other / custom specialty</option>
      </select>
      {customSpecialty&&<label>Custom specialty<input maxLength={8000} value={fields.specialty} onChange={e=>update('specialty',e.target.value)}/></label>}
    </div>:k==='reaction' &&section.key==='allergies'?<fieldset key={k} className="timing-options">
      <legend>Reaction (select all that apply)</legend>
      {reactionChoices.map(value=><label key={value}><input type="checkbox" checked={selectedReactions.includes(value)} onChange={e=>{
        const selected=e.target.checked?[...selectedReactions,value]:selectedReactions.filter(v=>v!==value);
        update('reaction',selected.length>1?JSON.stringify(selected):selected[0]??'');
      }}/>{value}</label>)}
      <div><label>Other reaction<input maxLength={500} value={customReaction} onChange={e=>setCustomReaction(e.target.value)}/></label>
        <button type="button" className="secondary" disabled={!customReaction.trim()} onClick={()=>{
          const selected=Array.from(new Set([...selectedReactions,customReaction.trim()]));
          update('reaction',selected.length>1?JSON.stringify(selected):selected[0]??'');setCustomReaction('');
        }}>Add reaction</button></div>
    </fieldset>:k==='indication' &&section.key==='medications'?<fieldset key={k} className="timing-options">
      <legend>Indication (select all that apply)</legend>
      {indicationChoices.map(value=><label key={value}><input type="checkbox" checked={selectedIndications.includes(value)} onChange={e=>{
        const selected=e.target.checked?[...selectedIndications,value]:selectedIndications.filter(v=>v!==value);
        update('indication',selected.length>1?JSON.stringify(selected):selected[0]??'');
      }}/>{value}{!conditionNames.includes(value)&&' (previously recorded)'}</label>)}
      <small>{conditionNames.length?'Choose one or more conditions.':'No conditions added yet.'} Add choices in this profile’s Medical conditions section.</small>
    </fieldset>:profileChoices[k]?<div key={k}>
      <label htmlFor={'medication-'+k}>{title}</label>
      <select id={'medication-'+k} value={fields[k]} onChange={e=>update(k,e.target.value)}>
        <option value="">Choose {profileChoices[k].prompt} (optional)</option>
        {fields[k]&&!sections.find(s=>s.key===profileChoices[k].key)?.items.some(r=>r.label===fields[k])&&
          <option value={fields[k]}>{fields[k]} (previously recorded)</option>}
        {Array.from(new Set(sections.find(s=>s.key===profileChoices[k].key)?.items.map(r=>r.label)??[])).map(name=>
          <option key={name} value={name}>{name}</option>)}
      </select>
      <small>Add choices in this profile’s {profileChoices[k].title} section.</small>
    </div>:k==='timing'&&section.key==='medications'?<fieldset key={k} className="timing-options">
      <legend>When to take (select all that apply)</legend>
      {['Morning','Noon','Afternoon','Evening','Bedtime','Before meals','With meals','After meals','On an empty stomach'].map(value=>{
        const selected=fields.timing?fields.timing.split('; '):[];
        return <label key={value}><input type="checkbox" checked={selected.includes(value)} onChange={e=>{
          update('timing',(e.target.checked?[...selected,value]:selected.filter(v=>v!==value)).join('; '));
        }}/>{value}</label>;
      })}
    </fieldset>:k==='frequency'&&section.key==='medications'?<div key={k}>
      <label htmlFor="medication-frequency">Frequency</label>
      <select id="medication-frequency" value={customFrequency?'custom':fields.frequency} onChange={e=>{
        const value=e.target.value;setCustomFrequency(value==='custom');update('frequency',value==='custom'?'':value);
      }}>
        <option value="">Choose a frequency (optional)</option>
        {frequencies.map(value=><option key={value}>{value}</option>)}
        <option value="custom">Free text</option>
      </select>
      {customFrequency&&<label>Custom frequency<input maxLength={8000} value={fields.frequency} onChange={e=>update('frequency',e.target.value)}/></label>}
    </div>:k==='route'&&section.key==='medications'?<div key={k}>
      <label htmlFor="medication-route">Route</label>
      <select id="medication-route" value={customRoute?'other':fields.route} onChange={e=>{
        const value=e.target.value;setCustomRoute(value==='other');setAutomaticRoute('');update('route',value==='other'?'':value);
      }}>
        <option value="">Choose a route (optional)</option>
        {routes.map(value=><option key={value}>{value}</option>)}
        <option value="other">Other route</option>
      </select>
      {customRoute&&<label>Custom route<input maxLength={8000} value={fields.route} onChange={e=>{setAutomaticRoute('');update('route',e.target.value);}}/></label>}
      {catalogRoute&&(fields.route===catalogRoute?<small>From the selected catalog product. Confirm against the prescription.</small>:
        <button type="button" className="secondary" onClick={()=>{update('route',catalogRoute);setAutomaticRoute(catalogRoute);setCustomRoute(false);}}>Use catalog route: {catalogRoute}</button>)}
    </div>:k==='dose'&&liquidMedication?<div key={k}>
      <label htmlFor="prescribed-volume">Prescribed volume (mL)</label>
      <input id="prescribed-volume" inputMode="decimal" maxLength={8000} placeholder="e.g. 2.5 mL" value={fields.dose} onChange={e=>update('dose',e.target.value)}/>
      <small>Enter the amount from the prescription in mL.</small>
    </div>:k==='dose'&&section.key==='medications'?<div key={k}>
      <label htmlFor="prescribed-dose">Prescribed dose</label>
      <select id="prescribed-dose" value={customDose?'custom':fields.dose} onChange={e=>{
        const value=e.target.value;setCustomDose(value==='custom');update('dose',value==='custom'?'':value);
      }}>
        <option value="">Choose an amount</option>
        {doseChoices.map(value=><option key={value} value={value}>{value}</option>)}
        <option value="custom">Other / custom dose</option>
      </select>
      {customDose&&<label>Custom prescribed dose<input maxLength={8000} value={fields.dose} onChange={e=>update('dose',e.target.value)}/></label>}
    </div>:k==='strength'&&section.key==='medications'?<div key={k}>
      <label htmlFor="medication-strength">Strength / dose</label>
      <input id="medication-strength" list="medication-strengths" value={fields.strength} maxLength={8000} placeholder="Select a strength or type your own" onChange={e=>{
        update('strength',e.target.value);update('form','');setCode('');setCustomForm(false);selectCatalogRoute();
      }}/>
      <datalist id="medication-strengths">{Array.from(new Set(formOptions.map(f=>f.strength).filter(Boolean))).map(value=><option key={value} value={value}/>)}</datalist>
    </div>:k==='form'&&matchingForms.length>0?<div key={k}>
      <label htmlFor="medication-form">Form</label><select id="medication-form" value={customForm?'other':fields.form} onChange={e=>{
        const value=e.target.value;setCustomForm(value==='other');update('form',value==='other'?'':value);
        const exact=matchingForms.filter(f=>f.label===value);
        setCode(exact.length===1?exact[0].code:'');
        selectCatalogRoute(exact.length===1?exact[0].route:undefined);
      }}><option value="">Choose a form (optional)</option>
        {Array.from(new Set(matchingForms.map(f=>f.label))).sort().map(f=><option key={f}>{f}</option>)}
        <option value="other">Other form</option></select>
      {customForm&&<label>Other formulation<input maxLength={8000} value={fields.form} onChange={e=>{update('form',e.target.value);setCode('');selectCatalogRoute();}}/></label>}
    </div>:k==='ndc'?<Lookup key={k} kind="ndc" label={title} value={fields[k]} onChange={v=>update(k,v)} onPick={m=>update(k,m.code)}/>:
      <label key={k}>{title}{options[title]?<select aria-label={title} value={fields[k]} onChange={e=>update(k,e.target.value)}><option value="">{section.key==='allergies'?'Choose '+title.toLowerCase()+' (optional)':'Unspecified'}</option>
          {section.key==='allergies'&&['classification','severity'].includes(k)&&fields[k]==='Unknown'&&<option value="Unknown" disabled>Previously recorded as unknown</option>}
          {options[title].filter(v=>!(section.key==='allergies'&&['classification','severity'].includes(k)&&v==='Unknown')).map(v=><option key={v}>{v}</option>)}</select>:
        <input maxLength={8000} value={fields[k]} onChange={e=>{update(k,e.target.value);if(catalog==='rxnorm'&&k==='form'){setCode('');selectCatalogRoute();}}}/>}</label>)}
    {error&&<p role="alert">{error}</p>}<div><button disabled={busy}>Save entry</button><button className="secondary" type="button" onClick={cancel}>Cancel</button></div>
  </form>;
}
const sectionsUI: Record<string, [string, string]> = {
  medications: ['medication', 'Medical information'],
  conditions: ['condition', 'Medical information'],
  allergies: ['allergy or intolerance', 'Medical information'],
  history: ['procedure', 'Medical information'],
  devices: ['device', 'Medical information'],
  providers: ['provider', 'Care team and contacts'],
  pharmacies: ['pharmacy', 'Care team and contacts'],
  contacts: ['emergency contact', 'Care team and contacts'],
  insurance: ['insurance policy', 'Planning and notes'],
  directives: ['directive', 'Planning and notes'],
  notes: ['note', 'Planning and notes'],
};

type SectionView = {key:string; mode:'list'|'add'|'edit'; row?:Row};
const sectionIcons:Record<string,typeof Pill> = {
  medications:Pill, conditions:HeartPulse, allergies:ShieldAlert, contacts:Phone
};
const overviewKeys=['medications','allergies','conditions','contacts'];
function OverviewRecords({section}:{section:Section}){
  const medication=section.key==='medications';
  const items=section.items.filter(row=>!medication||row.status!=='Discontinued');
  const groups=medication?[
    ['Active',items.filter(r=>r.status==='Active')],
    ['Temporarily held',items.filter(r=>r.status==='On hold')],
    ['Status unverified',items.filter(r=>!r.status||r.status==='Unknown')]
  ] as const:[['',items]] as const;
  if(!items.length)return <p className="overview-empty">{medication?'No current medications recorded.':'No entries recorded.'}</p>;
  return <>{groups.map(([title,rows])=>rows.length>0&&<div key={title}>
    {title&&<h4>{title}</h4>}
    <ul className="overview-records">{rows.slice(0,4).map(r=>{
      const info=medication?[r.strength,r.dose,r.route,r.frequency].filter(Boolean).join(' · '):
        [r.severity,section.key==='allergies'?multiText(String(r.reaction??'')):r.reaction,section.key==='allergies'?'':r.status,r.details,r.phone].filter(Boolean).join(' · ');
      return <li key={r.id}><strong>{r.label}</strong>{r.status==='On hold'&&medication&&<small>On hold{r.hold?' · '+r.hold:''}</small>}
        {info&&<small>{medication&&r.status==='On hold'?'Regimen before hold: ':''}{info}</small>}</li>;
    })}</ul>{rows.length>4&&<small>{rows.length-4} more in this section</small>}
  </div>)}</>;
}
export function Dashboard({mid,writable}:{mid:number;writable:boolean}){
  const [data,setData]=useState<DashboardData|null>(null);
  const [view,setView]=useState<SectionView|null>(null);
  const [error,setError]=useState(''),[notice,setNotice]=useState('');
  const [menuOpen,setMenuOpen]=useState(false);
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
  const visibleSections=data?.sections.filter(s=>!['precautions','accessibility','hospitals'].includes(s.key))??[];
  const section=visibleSections.find(s=>s.key===view?.key);
  function open(event:React.MouseEvent<HTMLButtonElement>,key:string,mode:'list'|'add'){
    setMenuOpen(false);
    opener.current=event.currentTarget;
    setNotice('');
    setView({key,mode});
  }
  return <section className="medical-dashboard" aria-label="Medical dashboard">
    <button className="section-toggle secondary" aria-expanded={menuOpen} aria-controls="profile-navigation" onClick={()=>setMenuOpen(!menuOpen)}><Menu size={18}/> Sections</button>
    <aside id="profile-navigation" className={'profile-navigation'+(menuOpen?' is-open':'')}>
      <nav aria-label="Profile sections">
        <button aria-current={!view?'page':undefined} onClick={()=>{setView(null);setMenuOpen(false);setNotice('');}}><LayoutDashboard size={17}/>Overview</button>
        {data&&Array.from(new Set(visibleSections.map(s=>sectionsUI[s.key][1]))).map(group=><div key={group}>
          <h3>{group}</h3>
          {visibleSections.filter(s=>sectionsUI[s.key][1]===group).map(s=>{
            const Icon=sectionIcons[s.key]??ClipboardList;
            return <button key={s.key} aria-current={view?.key===s.key?'page':undefined} onClick={e=>open(e,s.key,'list')}><Icon size={16}/>{s.title}</button>;
          })}
        </div>)}
      </nav>
    </aside>
    <div className="profile-workspace">
    {error&&<p role="alert">{error}</p>}
    {!data&&!error&&<p>Loading records…</p>}
    {data&&!view&&<>
      <div className="overview-heading"><h2>Profile overview</h2>{writable&&<div className="quick-add">
        <button onClick={e=>open(e,'medications','add')}>Add medication</button>
        <button className="secondary" onClick={e=>open(e,'conditions','add')}>Add condition</button>
      </div>}</div>
      <div className="overview-panels">{overviewKeys.map(key=>{
        const s=data.sections.find(item=>item.key===key);
        if(!s)return null;
        const Icon=sectionIcons[key];
        return <article key={key} className={'overview-panel panel-'+key} aria-label={s.title}>
          <div className="panel-heading"><h3><Icon size={18}/>{s.title}</h3><button aria-label={'View '+s.title.toLowerCase()} onClick={e=>open(e,key,'list')}><ChevronRight size={18}/></button></div>
          <OverviewRecords section={s}/>
        </article>;
      })}</div>
    </>}
    {view&&section&&data&&<div className="section-detail">
      <div className="section-title-row">
        <h3 tabIndex={-1} ref={heading}>{view.mode==='list'?section.title:(view.mode==='add'?'Add ':'Edit ')+sectionsUI[section.key][0]}</h3>
        {view.mode==='list'&&writable&&<button onClick={()=>{setNotice('');setView({key:section.key,mode:'add'});}}>Add {sectionsUI[section.key][0]}</button>}
      </div>
      <p role="status">{notice}</p>
      {view.mode==='list'?<>
        {section.items.length===0?<p>No entries recorded.</p>:<ul>{section.items.map(r=><li key={r.id}>
          <strong>{r.label}</strong>{section.key!=='medications'&&section.key!=='conditions'&&r.catalog_code&&<small>{r.catalog_code}</small>}
          <dl>{Object.entries(section.fields).filter(([f])=>r[f]&&!(section.key==='allergies'&&f==='status')).map(([f,label])=><div key={f}><dt>{label}</dt><dd>{((section.key==='medications'&&f==='indication')||(section.key==='allergies'&&f==='reaction'))?multiText(String(r[f])):r[f]}</dd></div>)}</dl>
          {writable&&<button className="secondary" onClick={()=>{setNotice('');setView({key:section.key,mode:'edit',row:r});}}>Edit entry</button>}
        </li>)}</ul>}</>:
        <Editor key={section.key+':'+view.row?.id} section={section} options={data.options} sections={data.sections} row={view.row}
          cancel={()=>setView(null)} onSave={async payload=>{
            await api(path+'/'+section.key,payload);
            setData(await api(path));setNotice('Entry saved.');setView({key:section.key,mode:'list'});
          }}/>}
    </div>}
    </div>
  </section>;
}
