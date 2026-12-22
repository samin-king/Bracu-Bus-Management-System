import React from 'react';
import {it,expect,vi,beforeEach} from 'vitest';
import {render,screen,fireEvent,waitFor} from '@testing-library/react';
import {MemoryRouter,Routes,Route,Link} from 'react-router-dom';
import {SavedRouteRedirect,SaveRouteButton} from '../components/SavedRoute.jsx';
import {savedRouteApi as api} from '../services/savedRouteApi.js';
vi.mock('../services/savedRouteApi.js',()=>({savedRouteApi:{get:vi.fn(),save:vi.fn(),remove:vi.fn(),ready:vi.fn()}}));
beforeEach(()=>{vi.resetAllMocks();sessionStorage.clear();api.get.mockResolvedValue(null);api.ready.mockResolvedValue({booking:null});});
it('saves one route, replaces it and removes the preference',async()=>{
 api.get.mockResolvedValue({variantId:'1',name:'Uttara'});api.save.mockResolvedValue({variantId:'2',name:'Mirpur'});api.remove.mockResolvedValue({removed:true});
 render(<SaveRouteButton variantId="2" routeName="Mirpur"/>);fireEvent.click(await screen.findByRole('button',{name:'Replace saved route'}));await screen.findByText('Mirpur is your only saved route.');expect(api.save).toHaveBeenCalledWith('2');expect(screen.getByRole('button',{name:'Route saved'})).toBeDisabled();fireEvent.click(screen.getByRole('button',{name:'Remove saved route'}));await screen.findByText('Saved route removed.');expect(api.remove).toHaveBeenCalledTimes(1);
});
it('redirects dashboard to the exact server-approved route/date/trip',async()=>{
 api.ready.mockResolvedValue({booking:{tripId:'schedule:8',scheduleId:'8',variantId:'2',direction:'inbound',travelDate:'2030-01-02'}});
 render(<MemoryRouter><SavedRouteRedirect studentId="1"/><Routes><Route path="/" element={<p>Dashboard</p>}/><Route path="/book" element={<p>Booking destination</p>}/></Routes></MemoryRouter>);await screen.findByText('Booking destination');
});
it('never interrupts an existing booking selection',async()=>{
 api.ready.mockResolvedValue({booking:{tripId:'schedule:8',scheduleId:'8',variantId:'2',direction:'inbound',travelDate:'2030-01-02'}});
 render(<MemoryRouter initialEntries={['/book']}><SavedRouteRedirect studentId="1"/><Routes><Route path="/book" element={<p>My current selection</p>}/></Routes></MemoryRouter>);await waitFor(()=>expect(api.ready).toHaveBeenCalled());expect(screen.getByText('My current selection')).toBeInTheDocument();
});
it('shows save failure instead of claiming the route was saved',async()=>{
 api.save.mockRejectedValue(new Error('Save failed'));render(<SaveRouteButton variantId="2" routeName="Mirpur"/>);const button=await screen.findByRole('button',{name:'Save this route'});await waitFor(()=>expect(button).toBeEnabled());fireEvent.click(button);expect(await screen.findByRole('alert')).toHaveTextContent('Save failed');
});

it('allows dashboard and tracking navigation after the automatic redirect and across remounts',async()=>{
 api.ready.mockResolvedValue({booking:{tripId:'schedule:8',scheduleId:'8',variantId:'2',direction:'inbound',travelDate:'2030-01-02'}});
 function App({initial='/'}){return <MemoryRouter initialEntries={[initial]}><SavedRouteRedirect studentId="1"/><Link to="/">Dashboard link</Link><Link to="/tracking">Tracking link</Link><Routes><Route path="/" element={<p>Dashboard page</p>}/><Route path="/tracking" element={<p>Tracking page</p>}/><Route path="/book" element={<p>Booking destination</p>}/></Routes></MemoryRouter>;}
 const first=render(<App/>);await screen.findByText('Booking destination');fireEvent.click(screen.getByRole('link',{name:'Dashboard link'}));await screen.findByText('Dashboard page');fireEvent(window,new Event('focus'));await waitFor(()=>expect(api.ready).toHaveBeenCalledTimes(2));expect(screen.getByText('Dashboard page')).toBeInTheDocument();fireEvent.click(screen.getByRole('link',{name:'Tracking link'}));await screen.findByText('Tracking page');first.unmount();render(<App initial="/tracking"/>);await waitFor(()=>expect(api.ready).toHaveBeenCalledTimes(3));expect(screen.getByText('Tracking page')).toBeInTheDocument();
});
