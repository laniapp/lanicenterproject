/**
 * Routes support.lanicenter.com → lanicenter.com origin with a gateway
 * header so Lani Express treats the request as the support host surface.
 */
export default {
  async fetch(request, env) {
    const incoming = new URL(request.url);
    const target = new URL(incoming.pathname + incoming.search, 'https://lanicenter.com');

    const headers = new Headers(request.headers);
    headers.set('X-Lani-Support-Gateway', env.GATEWAY_SECRET || '');
    headers.set('X-Forwarded-Host', 'support.lanicenter.com');
    headers.delete('cf-connecting-ip'); // let CF set on the second hop

    const init = {
      method: request.method,
      headers,
      redirect: 'manual'
    };
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      init.body = request.body;
    }

    const res = await fetch(new Request(target.toString(), init));
    const outHeaders = new Headers(res.headers);
    // Avoid leaking upstream app cookies domain issues for desk — keep as-is
    return new Response(res.body, {
      status: res.status,
      statusText: res.statusText,
      headers: outHeaders
    });
  }
};
