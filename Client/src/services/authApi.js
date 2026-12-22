async function request(path, options = {}) {
  const response = await fetch(`/api/auth${path}`, { credentials: 'include', cache: 'no-store', ...options });
  if (response.status === 401 && path === '/me') return null;
  if (!response.ok) {
    const data=typeof response.json==='function' ? await response.json().catch(()=>null) : null;
    const messages={invalid_demo_credentials:'Email or local demo password is incorrect.',too_many_attempts:'Too many login attempts. Please try again later.',email_not_configured:'Email sign-in is not configured. Contact the transport administrator.',
      email_delivery_failed:'The sign-in email could not be delivered. Please try again later.',
      oauth_not_configured:'Google sign-in is not configured.'};
    const error=new Error(messages[data?.error] || 'Authentication is temporarily unavailable. Please try again.');error.status=response.status;throw error;
  }
  return response.status === 204 ? null : response.json();
}
export const authApi = {
  localDemoLogin:(email,password)=>request('/development/password-login',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password})}),
  async requestEmail(email) {
    const options={method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email})};
    if (import.meta.env.DEV && ['localhost','127.0.0.1','[::1]'].includes(window.location.hostname)) {
      try {return await request('/development/email-login',options);}
      catch(error) {if(error.status!==404) throw error;}
    }
    return request('/email',options);
  },
  verifyEmail(token) {return request('/email/verify',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token})});},
  me() { return request('/me'); },
  logout() { return request('/logout', { method: 'POST' }); }
};
