import React from 'react';
import {it,expect,vi,beforeEach} from 'vitest';
import {render,screen,fireEvent,waitFor} from '@testing-library/react';
import {MemoryRouter,Routes,Route} from 'react-router-dom';
import {SavedRouteRedirect,SaveRouteButton} from '../components/SavedRoute.jsx';
import {savedRouteApi as api} from '../services/savedRouteApi.js';
vi.mock('../services/savedRouteApi.js',()=>({savedRouteApi:{get:vi.fn(),save:vi.fn(),remove:vi.fn(),ready:vi.fn()}}));
beforeEach(()=>{vi.resetAllMocks();api.get.mockResolvedValue(null);api.ready.mockResolvedValue({booking:null});});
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
