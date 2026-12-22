import {isDesktopHost} from '../services/localLoginMode.js';
vi.mock('../services/localLoginMode.js',()=>({isDesktopHost:vi.fn(()=>false)}));
import React from 'react';
import {it,expect,vi,afterEach} from 'vitest';
import {render,screen,fireEvent,waitFor} from '@testing-library/react';
import {MemoryRouter} from 'react-router-dom';
import Login from '../pages/Login.jsx';
import {AuthContext} from '../hooks/useAuth.js';
import {authApi} from '../services/authApi.js';
vi.mock('../services/authApi.js',()=>({authApi:{localDemoLogin:vi.fn(),requestEmail:vi.fn()}}));
afterEach(()=>{vi.unstubAllEnvs();vi.resetAllMocks();});
const view=refresh=>render(<MemoryRouter><AuthContext.Provider value={{authenticated:false,loading:false,refresh}}><Login/></AuthContext.Provider></MemoryRouter>);
it('uses local password login without sending email when explicitly enabled',async()=>{
 vi.stubEnv('VITE_LOCAL_DEMO_LOGIN','true');authApi.localDemoLogin.mockResolvedValue({authenticated:true});const refresh=vi.fn();view(refresh);
 fireEvent.change(screen.getByLabelText('BRACU email'),{target:{value:'student.test@g.bracu.ac.bd'}});fireEvent.change(screen.getByLabelText('Local demo password'),{target:{value:'test-local-password'}});fireEvent.click(screen.getByRole('button',{name:'Login',exact:true}));
 await waitFor(()=>expect(refresh).toHaveBeenCalled());expect(authApi.localDemoLogin).toHaveBeenCalledWith('student.test@g.bracu.ac.bd','test-local-password');expect(authApi.requestEmail).not.toHaveBeenCalled();expect(screen.getByLabelText('Local demo password')).toHaveValue('');
});
it('does not offer demo passwords in the normal email login flow',()=>{
 vi.stubEnv('VITE_LOCAL_DEMO_LOGIN','false');view(vi.fn());expect(screen.queryByLabelText('Local demo password')).not.toBeInTheDocument();
});
it('localhost desktop uses email-only flow even while phone demo mode is enabled',async()=>{
 vi.stubEnv('VITE_LOCAL_DEMO_LOGIN','true');isDesktopHost.mockReturnValue(true);authApi.requestEmail.mockResolvedValue({authenticated:true});const refresh=vi.fn();view(refresh);
 expect(screen.queryByLabelText('Local demo password')).not.toBeInTheDocument();fireEvent.change(screen.getByLabelText('BRACU email'),{target:{value:'student.test@g.bracu.ac.bd'}});fireEvent.click(screen.getByRole('button',{name:'Login',exact:true}));await waitFor(()=>expect(refresh).toHaveBeenCalled());expect(authApi.localDemoLogin).not.toHaveBeenCalled();expect(authApi.requestEmail).toHaveBeenCalledWith('student.test@g.bracu.ac.bd');
});
