export async function api(path:string, body?: object) {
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
