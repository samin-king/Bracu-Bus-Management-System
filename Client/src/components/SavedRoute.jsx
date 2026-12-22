import React,{useEffect,useRef,useState} from 'react';
import {useLocation,useNavigate} from 'react-router-dom';
import {savedRouteApi as api} from '../services/savedRouteApi.js';
export function SavedRouteRedirect({studentId}) {
 const navigate=useNavigate(),location=useLocation(),path=useRef(location.pathname),seen=useRef(new Set()),navigateRef=useRef(navigate);path.current=location.pathname;navigateRef.current=navigate;
 useEffect(()=>{
  let active=true,pending=false;seen.current.clear();
  async function check(){
   if(pending||document.visibilityState==='hidden')return;pending=true;
   try{const {booking}=await api.ready();if(!active||!booking)return;
    const key=booking.tripId+':'+booking.travelDate,storageKey='bracu:saved-route-redirect:'+studentId+':'+key;
    if(seen.current.has(key))return;
    try{if(sessionStorage.getItem(storageKey))return;}catch{/* In-memory guard remains available if browser storage is blocked. */}
    // Never discard a booking review, seat selection, complaint draft or profile form.
    if(path.current!=='/'&&path.current!=='/tracking')return;
    seen.current.add(key);
    try{sessionStorage.setItem(storageKey,'1');}catch{/* Keep the in-memory guard. */}
    navigateRef.current('/book?'+new URLSearchParams({variant:booking.variantId,direction:booking.direction,date:booking.travelDate,schedule:booking.scheduleId}));
   }catch{/* Keep the current page usable when a background check fails. */}finally{pending=false;}
  }
  check();const timer=setInterval(check,30000);window.addEventListener('focus',check);document.addEventListener('visibilitychange',check);
  return()=>{active=false;clearInterval(timer);window.removeEventListener('focus',check);document.removeEventListener('visibilitychange',check);};
 },[studentId]);
 return null;
}
export function SaveRouteButton({variantId,routeName}) {
 const [saved,setSaved]=useState(null),[loading,setLoading]=useState(true),[busy,setBusy]=useState(false),[error,setError]=useState(''),[notice,setNotice]=useState('');
 useEffect(()=>{let active=true;api.get().then(data=>{if(active)setSaved(data);},()=>{if(active)setError('Saved route could not be loaded.');}).finally(()=>{if(active)setLoading(false);});return()=>{active=false;};},[]);
 async function update(remove=false){if(busy)return;setBusy(true);setError('');setNotice('');try{const result=remove?await api.remove():await api.save(variantId);setSaved(remove?null:result);setNotice(remove?'Saved route removed.':`${routeName} is your only saved route.`);}catch(failure){setError(failure.message);}finally{setBusy(false);}}
 return <section className="info-note" aria-label="Saved route"><div><strong>{saved?`Saved route: ${saved.name}`:'Save one preferred route'}</strong><p>When its booking window opens, the dashboard takes you to booking automatically while the app is open. You still choose your stoppage and confirm the ticket.</p>
 {variantId&&<button type="button" disabled={loading||busy||saved?.variantId===variantId} onClick={()=>update()}>{saved?.variantId===variantId?'Route saved':saved?'Replace saved route':'Save this route'}</button>}
 {saved&&<button type="button" disabled={busy} onClick={()=>update(true)}>Remove saved route</button>}{notice&&<p role="status">{notice}</p>}{error&&<p role="alert">{error}</p>}</div></section>;
}
