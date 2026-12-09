const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, x-api-key, Authorization",
};

const UPSTREAM_HOST = "y2mate-api.ofpigi.com";

export default {
  async fetch(request) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }

    const url = new URL(request.url);
    url.hostname = UPSTREAM_HOST;

    const upstream = await fetch(new Request(url, request));
    const headers = new Headers(upstream.headers);
    Object.entries(CORS_HEADERS).forEach(([k, v]) => headers.set(k, v));

    return new Response(upstream.body, {
      status: upstream.status,
      statusText: upstream.statusText,
      headers,
    });
  },
};
