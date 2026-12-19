import {api} from './api.mjs';

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (path.startsWith('/api/')) return api(request,env.DB);
    if (!['GET','HEAD'].includes(request.method)) return new Response(null,{status:405});
    const item = resources[path === '/' ? '/index.html' : path];
    if (!item) return new Response(null,{status:404});
    const [type, bytes] = item;
    return new Response(request.method === 'HEAD' ? null : Uint8Array.from(atob(bytes),ch => ch.charCodeAt(0)),{
      headers: {
        'Content-Type':type, 'Cache-Control':'private, no-cache',
        'Referrer-Policy':'no-referrer', 'X-Content-Type-Options':'nosniff',
        'Content-Security-Policy': "default-src 'self'; object-src 'none'; base-uri 'none'; style-src 'self' 'unsafe-inline'; form-action 'self'"
      }
    });
  }
};
