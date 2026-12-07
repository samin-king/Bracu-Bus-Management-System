async function request(path='',options={}) {
 const response=await fetch('/api/student/saved-route'+path,{credentials:'include',cache:'no-store',...options,headers:{'Content-Type':'application/json'}});
 const data=await response.json();
 if(!response.ok)throw new Error(data.error==='route_not_found'?'This route is no longer available.':'Saved route could not be updated. Please retry.');
 return data;
}
export const savedRouteApi={get:()=>request(),save:variantId=>request('',{method:'PUT',body:JSON.stringify({variantId})}),remove:()=>request('',{method:'DELETE'}),ready:()=>request('/ready')};
