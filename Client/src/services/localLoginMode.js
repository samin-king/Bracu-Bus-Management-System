export const isDesktopHost = (host=window.location.hostname) => ['localhost','127.0.0.1','[::1]'].includes(host);
